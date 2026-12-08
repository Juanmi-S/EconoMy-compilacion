import EconoMyCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Restaurar una copia de seguridad: elegir el archivo, pedir su contraseña si va cifrada,
/// confirmar y restaurar. Lo usan Ajustes → Copia de seguridad y la bienvenida.
///
/// La copia se comprueba entera antes de preguntar nada y, si la restauración falla a medias,
/// los datos se quedan como estaban (`Copias.restaurar`).
struct RestauradorDeCopias: ViewModifier {
    /// Abre el selector de archivos.
    @Binding var eligiendo: Bool
    /// Se llama en cuanto la copia se ha restaurado.
    var alRestaurar: (CopiaDeSeguridad) -> Void

    @Environment(\.modelContext) private var contexto
    @State private var pidiendoContrasena = false
    /// El archivo protegido que se va a abrir cuando llegue la contraseña.
    @State private var archivoProtegido: Data?
    /// La copia ya descifrada, que se ofrece restaurar al cerrarse la hoja de la contraseña.
    @State private var copiaAbierta: CopiaDeSeguridad?
    @State private var copiaARestaurar: CopiaDeSeguridad?
    @State private var mensaje: String?
    /// El archivo se está leyendo (fuera del hilo de la pantalla): no se puede lanzar otra lectura.
    @State private var leyendo = false

    func body(content: Content) -> some View {
        content
            .disabled(leyendo)
            .overlay {
                if leyendo {
                    ProgressView("Leyendo la copia…")
                        .padding()
                        .background(.regularMaterial, in: .rect(cornerRadius: 12))
                }
            }
            .fileImporter(isPresented: $eligiendo, allowedContentTypes: [.json]) { resultado in
                switch resultado {
                case .success(let url):
                    leer(url)
                case .failure(let error):
                    mensaje = "No se ha podido abrir el archivo: \(error.localizedDescription)"
                }
            }
            .sheet(isPresented: $pidiendoContrasena, onDismiss: trasLaContrasena) {
                HojaContrasenaCopia(modo: .abrir, continuar: abrirProtegida)
            }
            .alert(
                "¿Restaurar la copia?",
                isPresented: Binding(get: { copiaARestaurar != nil }, set: { if !$0 { copiaARestaurar = nil } }),
                presenting: copiaARestaurar
            ) { copia in
                Button("Restaurar", role: .destructive) { restaurar(copia) }
                Button("Cancelar", role: .cancel) {}
            } message: { copia in
                Text(Self.pregunta(copia))
            }
            .alert(
                "Copia de seguridad",
                isPresented: Binding(get: { mensaje != nil }, set: { if !$0 { mensaje = nil } })
            ) {
                Button("Aceptar", role: .cancel) {}
            } message: {
                Text(mensaje ?? "")
            }
    }

    static func pregunta(_ copia: CopiaDeSeguridad) -> String {
        "Se sustituirán todos los datos por los de la copia del \(Formato.fechaCorta(copia.fecha)): "
            + "\(contenido(copia)). Los de ahora se guardan en la app por si quieres deshacerlo."
    }

    static func hecho(_ copia: CopiaDeSeguridad) -> String {
        "Copia restaurada: \(contenido(copia))."
    }

    /// «1 cuenta y 12 transacciones».
    private static func contenido(_ copia: CopiaDeSeguridad) -> String {
        let cuentas = copia.cuentas.count == 1 ? "1 cuenta" : "\(copia.cuentas.count) cuentas"
        let transacciones = copia.movimientos.count == 1 ? "1 transacción" : "\(copia.movimientos.count) transacciones"
        return "\(cuentas) y \(transacciones)"
    }

    private func leer(_ url: URL) {
        guard !leyendo else { return }
        leyendo = true
        Task {
            defer { leyendo = false }
            do {
                switch try await Copias.leer(url) {
                case .protegida(let datos):
                    archivoProtegido = datos
                    pidiendoContrasena = true
                case .abierta(let copia):
                    copiaARestaurar = copia
                }
            } catch {
                Copias.anotarSiEsInesperado(error)
                mensaje = Copias.motivo(error)
            }
        }
    }

    /// Descifra con la contraseña y comprueba la copia. Devuelve lo que hay que decir si falla.
    private func abrirProtegida(_ contrasena: String) async -> String? {
        guard let archivo = archivoProtegido else { return "Vuelve a elegir el archivo." }
        do {
            // Descifrar y comprobar la copia van juntos y fuera del hilo de la pantalla.
            copiaAbierta = try await Task.detached(priority: .userInitiated) {
                try Copias.abrir(try CifradoDeCopias.abrir(archivo, contrasena: contrasena))
            }.value
            return nil
        } catch {
            Copias.anotarSiEsInesperado(error)
            return Copias.motivo(error)
        }
    }

    /// Al cerrarse la hoja de la contraseña: pregunta si restaurar.
    private func trasLaContrasena() {
        archivoProtegido = nil
        if let copia = copiaAbierta {
            copiaAbierta = nil
            copiaARestaurar = copia
        }
    }

    private func restaurar(_ copia: CopiaDeSeguridad) {
        do {
            try Copias.restaurar(copia, en: contexto)
            Self.trasSustituirLosDatos(aviso: Self.hecho(copia))
            alRestaurar(copia)
        } catch {
            if !(error is ProblemaDeCopia) { Diagnostico.compartido.error(.restaurarCopia, error) }
            mensaje = Copias.motivo(error)
        }
    }

    /// Los datos han cambiado todos de golpe: las pantallas abiertas se vuelven a montar (las
    /// que enseñaban datos que ya no existen cerrarían la app) y el aviso sale desde la raíz,
    /// que es lo único que sigue en pie.
    static func trasSustituirLosDatos(aviso: String) {
        ErroresDeGuardado.compartido.avisar(titulo: "Copia de seguridad", mensaje: aviso)
        ReinicioDePantallas.compartido.reiniciar()
    }
}

extension View {
    /// Añade a la pantalla todo lo necesario para restaurar una copia de seguridad.
    func restauradorDeCopias(
        eligiendo: Binding<Bool>, alRestaurar: @escaping (CopiaDeSeguridad) -> Void = { _ in }
    ) -> some View {
        modifier(RestauradorDeCopias(eligiendo: eligiendo, alRestaurar: alRestaurar))
    }
}
