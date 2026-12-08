import Charts
import EconoMyCore
import SwiftUI

/// Cifra destacada con su título y un detalle opcional.
struct TarjetaDato: View {
    let titulo: String
    let valor: String
    var detalle: String?

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        let contenido = VStack(alignment: .leading, spacing: 4) {
            Text(titulo)
                .font(.caption)
                .foregroundStyle(.secondary)
            if tamanoLetra.isAccessibilitySize {
                // Con letra de accesibilidad la cifra crece entera, sin encogerse ni marcos propios.
                Text(valor)
                    .font(.title3.weight(.semibold))
            } else {
                Text(valor)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let detalle {
                Text(detalle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        // El ancho completo solo hace falta en la rejilla (letra normal). Con letra de
        // accesibilidad la tarjeta va en una columna y se deja como las filas de «Más detalle»,
        // sin marco, que la auditoría no marca.
        if tamanoLetra.isAccessibilitySize {
            contenido
        } else {
            contenido.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
