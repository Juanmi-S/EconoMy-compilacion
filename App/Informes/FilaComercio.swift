import EconoMyCore
import SwiftUI

/// Un comercio con lo gastado y el número de pagos.
struct FilaComercio: View {
    let comercio: GastoComercio
    let maximo: Decimal

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FilaAdaptable {
                VStack(alignment: .leading, spacing: 2) {
                    Text(comercio.comercio)
                        .unaLineaSalvoConLetraGrande()
                    Text(comercio.movimientos == 1 ? "1 pago" : "\(comercio.movimientos) pagos")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } cifra: {
                Text(Formato.dinero(comercio.total))
                    .monospacedDigit()
            }
            BarraProporcion(fraccion: maximo > 0 ? Formato.doble(comercio.total / maximo) : 0)
        }
        .padding(.vertical, 2)
    }
}
