import Charts
import EconoMyCore
import SwiftData
import SwiftUI

struct CabeceraPatrimonio: View {
    let patrimonio: Decimal
    let evolucion: [PuntoPatrimonio]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Patrimonio neto")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(Formato.dinero(patrimonio))
                .font(.title.weight(.semibold))
                .monospacedDigit()
            if evolucion.count > 1 {
                GraficoPatrimonio(puntos: evolucion)
                    .frame(height: 120)
            }
        }
        .padding(.vertical, 6)
    }
}
