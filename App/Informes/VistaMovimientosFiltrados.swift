import EconoMyCore
import SwiftData
import SwiftUI

/// Transacciones de una categoría en un periodo (se llega desde Gastos por categoría).
struct VistaMovimientosFiltrados: View {
    let titulo: String
    let rango: RangoDeMeses
    let categoriaID: UUID?

    @Query(sort: \MovimientoGuardado.fecha, order: .reverse) private var movimientos: [MovimientoGuardado]
    @Query private var categorias: [CategoriaGuardada]
    @Query private var cuentas: [CuentaGuardada]
    @State private var editando: MovimientoGuardado?

    init(titulo: String, rango: RangoDeMeses, categoriaID: UUID?) {
        self.titulo = titulo
        self.rango = rango
        self.categoriaID = categoriaID
        // Solo las de esa categoría en esas fechas: la pantalla no enseña nada más.
        let limites = rango.limites()
        _movimientos = Query(
            filter: Consultas.entre(limites.desde, limites.hasta, categoria: categoriaID),
            sort: \MovimientoGuardado.fecha, order: .reverse)
    }

    var body: some View {
        let limites = rango.limites()
        let compartidas = Set(cuentas.filter(\.compartida).map(\.id))
        let lista = movimientos.filter {
            !compartidas.contains($0.cuentaID ?? UUID())
                && $0.fecha >= limites.desde && $0.fecha < limites.hasta
                && $0.categoriaID == categoriaID
                && $0.transferenciaPar == nil
                && ($0.importe < 0 || categoriaID != nil)
        }
        let categoria = categorias.first { $0.id == categoriaID }

        List {
            Section(Formato.rango(rango)) {
                ForEach(lista) { movimiento in
                    Button {
                        editando = movimiento
                    } label: {
                        FilaMovimiento(
                            movimiento: movimiento, categoria: categoria,
                            cuenta: cuentas.first { $0.id == movimiento.cuentaID })
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .overlay {
            if lista.isEmpty {
                ContentUnavailableView("Sin transacciones", systemImage: "tray")
            }
        }
        .navigationTitle(titulo)
        .tituloDePantalla()
        .sheet(item: $editando) { movimiento in
            FormularioMovimiento(movimiento: movimiento)
        }
    }
}
