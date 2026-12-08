import EconoMyCore
import SwiftUI

/// Necesidades, caprichos o ahorro frente a lo que propone la regla 50/30/20.
struct FilaReparto: View {
    let nombre: String
    let importe: Decimal
    let fraccion: Decimal?
    /// Fracción de los ingresos que propone la regla 50/30/20.
    let objetivo: Double
    /// `true` si el objetivo es un máximo (necesidades, caprichos); `false` si es un mínimo (ahorro).
    let esMaximo: Bool

    private var valor: Double { fraccion.map(Formato.doble) ?? 0 }
    private var cumple: Bool { esMaximo ? valor <= objetivo : valor >= objetivo }

    private var cifra: some View {
        Text(Formato.dinero(importe))
            .monospacedDigit()
            .unaLineaSalvoConLetraGrande()
            .fixedSize(horizontal: false, vertical: true)
    }

    private var aviso: some View {
        EtiquetaEnLinea(simbolo: cumple ? "checkmark.circle.fill" : "exclamationmark.triangle.fill") {
            Text(cumple ? "Dentro del objetivo" : (esMaximo ? "Por encima del \(Int(objetivo * 100)) %" : "Por debajo del \(Int(objetivo * 100)) %"))
        }
        .foregroundStyle(cumple ? Estilo.ingreso : Color.secondary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FilaAdaptable {
                Text(nombre)
                    .font(.headline)
            } cifra: {
                Text(fraccion.map(Formato.porcentaje) ?? "—")
                    .font(.headline)
            }
            BarraProporcion(fraccion: valor, objetivo: objetivo)
            ViewThatFits(in: .horizontal) {
                HStack {
                    cifra
                    Spacer()
                    aviso
                }
                VStack(alignment: .leading, spacing: 4) {
                    cifra
                    aviso
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }
}
