import EconoMyCore
import SwiftUI
import UIKit

/// Icono de categoría (DESIGN.md): solo el símbolo, sin círculo, en el color sobrio de la
/// categoría y con un ancho fijo para que los nombres queden alineados.
struct IconoCategoria: View {
    let icono: String
    let color: String
    /// Ancho de referencia con el tamaño de letra normal; crece con Dynamic Type.
    var tamano: CGFloat = 34

    @ScaledMetric(relativeTo: .body) private var escala: CGFloat = 1

    var body: some View {
        Image(systemName: icono)
            .font(tamano >= 50 ? .largeTitle : .title3)
            .foregroundStyle(Color(categoria: color))
            .frame(width: tamano * 0.82 * escala)
            .accessibilityHidden(true)
    }
}
