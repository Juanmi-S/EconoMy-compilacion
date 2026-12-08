import EconoMyCore
import SwiftData
import SwiftUI

/// Las transacciones de un mes de una cuenta, por día. Se llega desde la cuenta compartida.
struct VistaTransaccionesDeCuenta: View {
    let cuenta: CuentaGuardada
    let mes: Mes

    @Query(sort: \MovimientoGuardado.fecha, order: .reverse) private var movimientos: [MovimientoGuardado]
    @Query private var categorias: [CategoriaGuardada]
    @State private var editando: MovimientoGuardado?

    init(cuenta: CuentaGuardada, mes: Mes) {
        self.cuenta = cuenta
        self.mes = mes
        // Solo las de esta cuenta en este mes.
        _movimientos = Query(
            filter: Consultas.deLaCuenta(cuenta.id, en: mes), sort: \MovimientoGuardado.fecha, order: .reverse)
    }

    var body: some View {
        let delMes = movimientos.filter { $0.cuentaID == cuenta.id && mes.contiene($0.fecha) }
        let categoriasPorID = Dictionary(categorias.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })

        List {
            TransaccionesPorDia(movimientos: delMes, categorias: categoriasPorID, editando: $editando)
        }
        .listSectionSpacing(.compact)
        .overlay {
            if delMes.isEmpty {
                ContentUnavailableView("Sin transacciones este mes", systemImage: "tray")
            }
        }
        .navigationTitle(Formato.mes(mes))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editando) { movimiento in
            FormularioMovimiento(movimiento: movimiento)
        }
    }
}
