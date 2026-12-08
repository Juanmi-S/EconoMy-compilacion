import EconoMyCore
import SwiftUI

/// Transacciones agrupadas por día, de la más reciente a la más antigua, una sección por día.
/// Al tocar una se abre para editarla.
struct TransaccionesPorDia: View {
    let movimientos: [MovimientoGuardado]
    let categorias: [UUID: CategoriaGuardada]
    /// Vacío dentro de una cuenta: ahí no hace falta repetir su nombre en cada fila.
    var cuentas: [UUID: CuentaGuardada] = [:]
    @Binding var editando: MovimientoGuardado?

    var body: some View {
        let porDia = Dictionary(grouping: movimientos) { Calendar.madrid.startOfDay(for: $0.fecha) }
        ForEach(porDia.keys.sorted(by: >), id: \.self) { dia in
            Section(Formato.dia(dia)) {
                ForEach((porDia[dia] ?? []).sorted { $0.fecha > $1.fecha }) { movimiento in
                    Button {
                        editando = movimiento
                    } label: {
                        FilaMovimiento(
                            movimiento: movimiento,
                            categoria: movimiento.categoriaID.flatMap { categorias[$0] },
                            cuenta: movimiento.cuentaID.flatMap { cuentas[$0] })
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
