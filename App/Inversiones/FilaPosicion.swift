import EconoMyCore
import SwiftData
import SwiftUI

struct FilaPosicion: View {
    let posicion: Posicion

    @ScaledMetric(relativeTo: .body) private var anchoDelIcono: CGFloat = 28

    var body: some View {
        FilaAdaptable {
            HStack(spacing: 12) {
                Image(systemName: posicion.activo.tipo.icono)
                    .foregroundStyle(.tint)
                    .frame(width: anchoDelIcono)
                VStack(alignment: .leading, spacing: 2) {
                    Text(posicion.activo.nombre)
                        .unaLineaSalvoConLetraGrande()
                    Text("\(Formato.cantidad(posicion.cantidad)) part. · \(posicion.activo.tipo.nombre)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } cifra: {
            VStack(alignment: .trailing, spacing: 2) {
                Text(Formato.dinero(posicion.valor))
                    .monospacedDigit()
                Text(Formato.conSigno(posicion.ganancia))
                    .font(.subheadline)
                    .foregroundStyle(posicion.ganancia > 0 ? Estilo.ingreso : Color.secondary)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}
