import EconoMyCore
import SwiftUI

/// Un tipo de producto de la compra con lo gastado, su parte y una barra.
struct FilaTipoProducto: View {
    let fila: GastoPorTipo
    let total: Decimal
    let maximo: Decimal

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FilaAdaptable(espacio: 10) {
                HStack(spacing: 10) {
                    IconoCategoria(icono: fila.tipo.icono, color: fila.tipo.color, tamano: 28)
                    Text(fila.tipo.nombre)
                }
            } cifra: {
                HStack(spacing: 10) {
                    Text(Formato.dinero(fila.gasto))
                        .monospacedDigit()
                    Text(total > 0 ? Formato.porcentaje(fila.gasto / total) : "")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .frame(minWidth: 40, alignment: .trailing)
                }
            }
            BarraProporcion(fraccion: maximo > 0 ? Formato.doble(fila.gasto / maximo) : 0)
                .padding(.leading, 38)
        }
        .padding(.vertical, 2)
    }
}
