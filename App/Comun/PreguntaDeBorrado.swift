import EconoMyCore
import SwiftUI

/// Lo que se pregunta antes de hacer algo que no se puede deshacer (paso 7.7). Antes, una
/// meta, un plan, un presupuesto, una operación o una regla se iban con un solo toque.
struct PreguntaDeBorrado: Equatable {
    let titulo: String
    let mensaje: String
    let boton: String

    static func meta(_ nombre: String) -> PreguntaDeBorrado {
        PreguntaDeBorrado(
            titulo: "¿Borrar la meta «\(nombre)»?",
            mensaje: "Solo se borra la meta: el dinero de la cuenta no se toca.",
            boton: "Borrar meta")
    }

    static func presupuesto(de categoria: String?) -> PreguntaDeBorrado {
        PreguntaDeBorrado(
            titulo: categoria.map { "¿Quitar el presupuesto de «\($0)»?" } ?? "¿Quitar este presupuesto?",
            mensaje: "Tus transacciones no cambian. Puedes volver a ponerlo cuando quieras.",
            boton: "Quitar presupuesto")
    }

    static let plan = PreguntaDeBorrado(
        titulo: "¿Quitar el plan de inversión?",
        mensaje: "No se apuntarán más compras de este plan y se quitan las que estaban por confirmar. "
            + "Las compras ya confirmadas se quedan.",
        boton: "Quitar plan")

    static func operacion(_ nombre: String, fecha: String) -> PreguntaDeBorrado {
        PreguntaDeBorrado(
            titulo: "¿Borrar esta operación?",
            mensaje: "\(nombre) del \(fecha). No podrás recuperarla.",
            boton: "Borrar operación")
    }

    static func regla(_ patron: String) -> PreguntaDeBorrado {
        PreguntaDeBorrado(
            titulo: "¿Borrar la regla de «\(patron)»?",
            mensaje: "Las transacciones que ya tienen categoría no cambian. "
                + "Las nuevas de este comercio dejarán de categorizarse solas.",
            boton: "Borrar regla")
    }

    /// Una categoría sin transacciones. `reglas` y `presupuestos` son los que se van con ella
    /// (el efecto del borrado, `Borrador.efecto`): solo se dicen si hay.
    static func categoria(_ nombre: String, reglas: Int = 0, presupuestos: Int = 0) -> PreguntaDeBorrado {
        var mensaje = "No tiene transacciones, así que ninguna cambia."
        let lasReglas = reglas == 1 ? "su regla" : "sus \(Plural.de(reglas, "regla", "reglas"))"
        switch (reglas > 0, presupuestos > 0) {
        case (true, true): mensaje += " También se borran \(lasReglas) y su presupuesto."
        case (true, false): mensaje += reglas == 1 ? " También se borra su regla." : " También se borran \(lasReglas)."
        case (false, true): mensaje += " También se borra su presupuesto."
        case (false, false): break
        }
        return PreguntaDeBorrado(
            titulo: "¿Borrar la categoría «\(nombre)»?",
            mensaje: mensaje,
            boton: "Borrar categoría")
    }

    /// Una cuenta sin transacciones ni activos (si no, no se puede borrar). `metas` son las que
    /// apuntaban a ella (`EfectoDeBorrado.metasSinCuenta`): se quedan, sin cuenta.
    static func cuenta(_ nombre: String, metas: Int = 0) -> PreguntaDeBorrado {
        var mensaje = "No tiene transacciones, así que ninguna cambia."
        if metas == 1 {
            mensaje += " Su meta se queda, sin cuenta."
        } else if metas > 1 {
            mensaje += " Sus \(Plural.de(metas, "meta", "metas")) se quedan, sin cuenta."
        }
        return PreguntaDeBorrado(
            titulo: "¿Borrar la cuenta «\(nombre)»?",
            mensaje: mensaje,
            boton: "Borrar cuenta")
    }

    /// Un pago recurrente añadido a mano. Los detectados no preguntan: se descartan y se
    /// recuperan desde «Descartados».
    static func recurrente(_ nombre: String) -> PreguntaDeBorrado {
        PreguntaDeBorrado(
            titulo: "¿Borrar el pago recurrente «\(nombre)»?",
            mensaje: "No podrás recuperarlo. Tus transacciones no cambian.",
            boton: "Borrar pago recurrente")
    }

    /// «Confirmar todo», en Por revisar: no borra nada, pero tampoco se puede deshacer.
    static func confirmarTodo(_ cuantas: Int) -> PreguntaDeBorrado {
        PreguntaDeBorrado(
            titulo: cuantas == 1 ? "¿Confirmar la transacción?" : "¿Confirmar las \(cuantas) transacciones?",
            mensaje: "Salen de Por revisar tal como están. Después puedes corregir cualquiera desde Transacciones.",
            boton: "Confirmar todo")
    }
}

extension View {
    /// Pregunta antes de seguir. `destructivo` pinta el botón en rojo: es lo normal en un borrado.
    func preguntarAntes(
        _ pregunta: PreguntaDeBorrado?, mostrando: Binding<Bool>, destructivo: Bool = true,
        alAceptar: @escaping () -> Void
    ) -> some View {
        confirmationDialog(pregunta?.titulo ?? "", isPresented: mostrando, titleVisibility: .visible) {
            Button(pregunta?.boton ?? "Borrar", role: destructivo ? .destructive : nil, action: alAceptar)
        } message: {
            Text(pregunta?.mensaje ?? "")
        }
    }
}

/// Lo común a las dos barras de «Deshacer» (Transacciones y Por revisar).
enum Deshacer {
    static let anuncioDeBorrado = "Transacción borrada. Al final de la pantalla está el botón Deshacer."
    static let anuncioDeRecuperado = "Transacción recuperada."

    /// Cuánto se queda «Deshacer» en pantalla. Con VoiceOver o con Control por botón, llegar
    /// hasta el botón lleva más de cinco segundos.
    static func segundos(conAyuda: Bool) -> Double {
        conAyuda ? 20 : 5
    }
}

/// La barra de «Deshacer» que sale al final de la pantalla al descartar una transacción, con
/// su aviso para VoiceOver. Se va sola a los cinco segundos (veinte con VoiceOver).
private struct BarraDeDeshacer: ViewModifier {
    @Binding var borrada: Borrador.TransaccionBorrada?
    let texto: String

    @Environment(\.modelContext) private var contexto

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if borrada != nil {
                    HStack {
                        Text(texto)
                        Spacer()
                        Button("Deshacer", action: deshacer)
                            .fontWeight(.semibold)
                    }
                    .padding()
                    .background(.regularMaterial, in: Capsule())
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .task(id: borrada?.movimiento.id) {
                guard borrada != nil else { return }
                Anuncios.decir("\(texto). Al final de la pantalla está el botón Deshacer.")
                let espera = Deshacer.segundos(conAyuda: Anuncios.conAyuda)
                try? await Task.sleep(for: .seconds(espera))
                // Si entretanto se ha descartado otra, esta espera ya está cancelada.
                if !Task.isCancelled { withAnimation { borrada = nil } }
            }
    }

    private func deshacer() {
        guard let borrada else { return }
        Borrador.deshacer(borrada, en: contexto)
        withAnimation { self.borrada = nil }
        Anuncios.decir(Deshacer.anuncioDeRecuperado)
    }
}

extension View {
    /// Mientras `borrada` tenga algo, ofrece deshacerlo al final de la pantalla.
    func ofreceDeshacer(_ borrada: Binding<Borrador.TransaccionBorrada?>, texto: String) -> some View {
        modifier(BarraDeDeshacer(borrada: borrada, texto: texto))
    }
}
