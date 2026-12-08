import EconoMyCore
import SwiftData
import SwiftUI

struct FilaProductoTicket: View {
    let linea: LineaTicket

    @ScaledMetric(relativeTo: .body) private var anchoDelIcono: CGFloat = 22

    var body: some View {
        FilaAdaptable(espacio: 10) {
            HStack(spacing: 10) {
                Image(systemName: linea.tipo.icono)
                    .foregroundStyle(Color(categoria: linea.tipo.color))
                    .frame(width: anchoDelIcono)
                VStack(alignment: .leading, spacing: 2) {
                    Text(AnalisisDeProductos.nombre(linea.descripcion))
                        .unaLineaSalvoConLetraGrande()
                    if let detalle {
                        Text(detalle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } cifra: {
            Text(Formato.dinero(linea.importe))
                .monospacedDigit()
        }
    }

    private var detalle: String? {
        switch linea.unidad {
        case .kilos:
            let peso = linea.cantidad.formatted(.number.precision(.fractionLength(3)).locale(Formato.es))
            return linea.precioUnitario.map { "\(peso) kg × \(Formato.dinero($0))/kg" } ?? "\(peso) kg"
        case .unidades:
            guard linea.cantidad > 1 else { return nil }
            let cantidad = linea.cantidad.formatted(.number.locale(Formato.es))
            return linea.precioUnitario.map { "\(cantidad) × \(Formato.dinero($0))" } ?? "\(cantidad) unidades"
        }
    }
}
