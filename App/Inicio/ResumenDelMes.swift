import Charts
import EconoMyCore
import SwiftData
import SwiftUI

/// El mes en tres cifras (DESIGN.md): ingresos, gastos y ahorro. Con letra grande, una debajo
/// de otra para no cortar importes.
struct ResumenDelMes: View {
    let actual: ResumenMes

    var body: some View {
        // Las tres cifras en una fila si caben enteras; si no (letra grande, importes largos),
        // una debajo de otra. Ninguna se corta ni se encoge.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) { cifras }
            VStack(alignment: .leading, spacing: 10) { cifras }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var cifras: some View {
        cifra("Ingresos", actual.ingresos, Estilo.ingreso)
        cifra("Gastos", actual.gastos, Color.primary)
        cifra("Ahorro", actual.ahorro, Color.primary)
    }

    private func cifra(_ titulo: String, _ importe: Decimal, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titulo)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(Formato.dinero(importe))
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
