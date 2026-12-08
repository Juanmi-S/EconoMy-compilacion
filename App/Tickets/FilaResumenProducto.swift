import EconoMyCore
import PDFKit
import SwiftUI

struct FilaResumenProducto: View {
    let producto: ResumenProducto

    var body: some View {
        FilaAdaptable {
            VStack(alignment: .leading, spacing: 2) {
                Text(producto.nombre)
                    .unaLineaSalvoConLetraGrande()
                Text("\(producto.comercio) · \(veces) · \(cantidad)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } cifra: {
            Text(Formato.dinero(producto.gasto))
                .monospacedDigit()
        }
    }

    private var veces: String {
        producto.compras == 1 ? "1 compra" : "\(producto.compras) compras"
    }

    private var cantidad: String {
        switch producto.unidad {
        case .kilos: "\(producto.cantidad.formatted(.number.precision(.fractionLength(2)).locale(Formato.es))) kg"
        case .unidades: "\(producto.cantidad.formatted(.number.locale(Formato.es))) ud."
        }
    }
}
