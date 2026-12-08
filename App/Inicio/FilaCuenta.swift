import Charts
import EconoMyCore
import SwiftData
import SwiftUI

struct FilaCuenta: View {
    let cuenta: CuentaGuardada
    let saldo: Decimal

    @ScaledMetric(relativeTo: .body) private var anchoDelIcono: CGFloat = 28

    var body: some View {
        FilaAdaptable {
            HStack(spacing: 12) {
                Image(systemName: cuenta.tipo.icono)
                    .foregroundStyle(.tint)
                    .frame(width: anchoDelIcono)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cuenta.nombre)
                    Text(cuenta.tipo.nombre)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } cifra: {
            Text(Formato.dinero(saldo))
                .monospacedDigit()
        }
        .contentShape(Rectangle())
    }
}
