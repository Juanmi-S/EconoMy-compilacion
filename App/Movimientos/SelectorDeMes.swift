import EconoMyCore
import SwiftUI

/// El mes con flechas para cambiarlo y, debajo, lo que entró y lo que salió.
struct SelectorDeMes: View {
    @Binding var mes: Mes
    let entradas: Decimal
    let salidas: Decimal
    /// Lo que cuentan las cifras con un filtro puesto («Supermercado en Nómina»). Se ve en los
    /// botones de filtro de encima; aquí solo lo oye VoiceOver.
    var filtro: String?

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        VStack(spacing: 10) {
            FlechasDePeriodo(
                titulo: Formato.mes(mes), haySiguiente: mes < Mes(contiene: .now),
                anterior: { mes = mes.anterior }, siguiente: { mes = mes.siguiente })

            // Con letra de accesibilidad, una cifra debajo de la otra para no partirlas.
            Group {
                if tamanoLetra.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 6) {
                        cifra(entradas, icono: "arrow.down.left", color: Estilo.ingreso, etiqueta: "Entra")
                        cifra(salidas, icono: "arrow.up.right", color: .primary, etiqueta: "Sale")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack {
                        cifra(entradas, icono: "arrow.down.left", color: Estilo.ingreso, etiqueta: "Entra")
                        Spacer()
                        cifra(salidas, icono: "arrow.up.right", color: .primary, etiqueta: "Sale")
                    }
                }
            }
            .font(.subheadline)
            .monospacedDigit()
        }
    }

    private func cifra(_ importe: Decimal, icono: String, color: Color, etiqueta: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icono)
            Text(Formato.dinero(importe))
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(etiqueta) \(Formato.dinero(importe))" + (filtro.map { ", solo \($0)" } ?? ""))
    }
}
