import SwiftUI

/// El teclado de la pantalla.
@MainActor
enum Teclado {
    /// Lo cierra, esté en el campo que esté.
    static func cerrar() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

extension View {
    /// «Listo» encima del teclado. El teclado numérico no tiene tecla para cerrarse y tapa
    /// media pantalla: sin esto solo se quita deslizando la lista. Se pone una vez por pantalla.
    func listoEnElTeclado() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") { Teclado.cerrar() }
                    .fontWeight(.semibold)
            }
        }
    }
}
