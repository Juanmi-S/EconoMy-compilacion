import EconoMyCore
import SwiftData
import SwiftUI

/// Borra algo cuando la pantalla que lo enseña ya se ha ido. Borrarlo con la pantalla delante
/// la deja leyendo un dato que ya no existe, y eso cierra la app.
///
/// Una hoja que borra lo que edita pone aquí lo que hay que borrar y se cierra. Si debajo hay
/// una ficha de eso mismo, la hoja se lo pasa a la ficha (`alBorrar`), que sale ella también
/// antes de borrar.
private struct BorraAlSalir: ViewModifier {
    let pendiente: Borrable?
    @Environment(\.modelContext) private var contexto

    func body(content: Content) -> some View {
        content.onDisappear {
            if let pendiente { Borrador.borrar(pendiente, en: contexto) }
        }
    }
}

extension View {
    /// Al desaparecer esta pantalla, borra `pendiente` (si lo hay) con todo lo que arrastra.
    func borraAlSalir(_ pendiente: Borrable?) -> some View {
        modifier(BorraAlSalir(pendiente: pendiente))
    }

    /// El aviso de por qué algo no se puede borrar.
    func avisoDeNoBorrar(_ motivo: Binding<String?>) -> some View {
        alert(
            "No se puede borrar",
            isPresented: Binding(get: { motivo.wrappedValue != nil }, set: { if !$0 { motivo.wrappedValue = nil } })
        ) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(motivo.wrappedValue ?? "")
        }
    }
}
