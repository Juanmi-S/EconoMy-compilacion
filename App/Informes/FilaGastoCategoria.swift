import EconoMyCore
import SwiftUI

/// Una categoría con lo gastado, su parte del total y una barra.
struct FilaGastoCategoria: View {
    let categoria: CategoriaGuardada?
    let gasto: GastoCategoria
    let totalGastos: Decimal
    let maximo: Decimal

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FilaAdaptable(espacio: 10) {
                HStack(spacing: 10) {
                    IconoCategoria(
                        icono: categoria?.icono ?? "questionmark",
                        color: categoria?.color ?? "#8E8E93",
                        tamano: 28)
                    Text(categoria?.nombre ?? "Sin categoría")
                        .unaLineaSalvoConLetraGrande()
                }
            } cifra: {
                HStack(spacing: 10) {
                    Text(Formato.dinero(gasto.total))
                        .monospacedDigit()
                    // Un ancho mínimo, no fijo: alinea los porcentajes y crece con la letra.
                    Text(totalGastos > 0 ? Formato.porcentaje(gasto.total / totalGastos) : "")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .frame(minWidth: 40, alignment: .trailing)
                }
            }
            BarraProporcion(fraccion: maximo > 0 ? Formato.doble(gasto.total / maximo) : 0)
                .padding(.leading, 38)
        }
        .padding(.vertical, 2)
    }
}
