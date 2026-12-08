import EconoMyCore
import SwiftUI

/// Lo que aporta cada uno a la cuenta compartida: las dos cifras, una barra con tu parte a la
/// izquierda y la de tu pareja a la derecha, y los porcentajes.
struct BarraReparto: View {
    let propia: Decimal
    let pareja: Decimal
    let fraccionPropia: Double

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        VStack(spacing: 8) {
            // Con letra de accesibilidad, una cifra debajo de la otra y cada una con las líneas
            // que necesite. No es `FilaAdaptable`: lo de la derecha lleva palabras, y allí la
            // cifra no se parte nunca.
            let grande = tamanoLetra.isAccessibilitySize
            let disposicion = grande
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 12))
            disposicion {
                Text("Tú \(Formato.dinero(propia))")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Tu pareja \(Formato.dinero(pareja))")
                    .frame(maxWidth: grande ? .infinity : nil, alignment: .leading)
            }
            .monospacedDigit()
            GeometryReader { geometria in
                HStack(spacing: 2) {
                    Capsule()
                        .fill(.tint)
                        .frame(width: max(4, (geometria.size.width - 2) * fraccionPropia))
                    Capsule()
                        .fill(Color.secondary.opacity(0.35))
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)
            HStack {
                Text(Formato.porcentaje(Decimal(fraccionPropia)))
                Spacer()
                Text(Formato.porcentaje(Decimal(1 - fraccionPropia)))
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityValue("Tu parte, \(Formato.porcentaje(Decimal(fraccionPropia)))")
    }
}
