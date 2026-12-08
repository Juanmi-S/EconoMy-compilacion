import SwiftUI

extension View {
    /// El título de las pantallas (DESIGN.md), siempre en la misma línea que los botones de la
    /// barra, sin la franja vacía bajo la isla dinámica y con aire antes del primer elemento:
    /// - pestañas principales (`principal`): grande y a la izquierda, porque no hay flecha de volver;
    /// - el resto: pequeño y centrado entre la flecha de volver y los botones, como en Emy.
    func tituloDePantalla(principal: Bool = false) -> some View {
        toolbarTitleDisplayMode(principal ? .inlineLarge : .inline)
            .contentMargins(.top, 12, for: .scrollContent)
    }
}
