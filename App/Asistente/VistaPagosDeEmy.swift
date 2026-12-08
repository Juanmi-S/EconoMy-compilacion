import EconoMyCore
import SwiftData
import SwiftUI

/// Las transacciones que forman una cifra de Emy: de una categoría (con sus subcategorías), de
/// un comercio o todas, en uno o varios periodos. Al comparar, un apartado por lado.
struct VistaPagosDeEmy: View {
    let apartados: [ApartadoEnlace]

    @Query(sort: \MovimientoGuardado.fecha, order: .reverse) private var movimientos: [MovimientoGuardado]
    @Query private var categorias: [CategoriaGuardada]
    @Query private var cuentas: [CuentaGuardada]

    init(apartados: [ApartadoEnlace]) {
        self.apartados = apartados
        // Solo lo que cae entre el primer instante de todos los apartados y el último: cada uno
        // se afina después con sus propios límites. Sin apartados no hay nada que enseñar.
        let desde = apartados.map(\.desde).min() ?? .distantPast
        let hasta = apartados.map(\.hasta).max() ?? .distantPast
        _movimientos = Query(filter: Consultas.entre(desde, hasta), sort: \MovimientoGuardado.fecha, order: .reverse)
    }

    /// Un mes o unos meses enteros (los enlaces de antes de poder elegir cualquier periodo).
    init(categoriaID: UUID?, comercio: String?, rango: RangoDeMeses) {
        let limites = rango.limites()
        self.init(apartados: [
            ApartadoEnlace(titulo: "", categoriaID: categoriaID, comercio: comercio, desde: limites.desde, hasta: limites.hasta)
        ])
    }

    var body: some View {
        let compartidas = Set(cuentas.filter(\.compartida).map(\.id))
        List {
            ForEach(Array(apartados.enumerated()), id: \.offset) { _, apartado in
                let lista = movimientos(de: apartado, sinCuentas: compartidas)
                Section {
                    if lista.isEmpty {
                        Text("Ninguna transacción")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(lista) { movimiento in
                        FilaMovimiento(
                            movimiento: movimiento,
                            categoria: categorias.first { $0.id == movimiento.categoriaID },
                            cuenta: cuentas.first { $0.id == movimiento.cuentaID })
                    }
                } header: {
                    if apartados.count > 1 { Text(apartado.titulo) }
                }
            }
        }
        .navigationTitle(titulo)
        .tituloDePantalla()
    }

    /// La categoría o el comercio, si todos los apartados son del mismo.
    private var titulo: String {
        let nombres = Set(apartados.map { apartado in
            categorias.first { $0.id == apartado.categoriaID }?.nombre ?? apartado.comercio ?? ""
        })
        if nombres.count == 1, let nombre = nombres.first, !nombre.isEmpty { return nombre }
        return "Transacciones"
    }

    private func movimientos(de apartado: ApartadoEnlace, sinCuentas compartidas: Set<UUID>) -> [MovimientoGuardado] {
        let hijas = Set(categorias.filter { $0.padreID == apartado.categoriaID && apartado.categoriaID != nil }.map(\.id))
        return movimientos.filter { movimiento in
            guard movimiento.fecha >= apartado.desde, movimiento.fecha < apartado.hasta,
                  !(movimiento.cuentaID.map { compartidas.contains($0) } ?? false) else { return false }
            if let categoriaID = apartado.categoriaID {
                return movimiento.categoriaID == categoriaID || movimiento.categoriaID.map { hijas.contains($0) } == true
            }
            if let comercio = apartado.comercio {
                return [movimiento.comercio, movimiento.conceptoOriginal, movimiento.titulo].contains {
                    $0.compare(comercio, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                }
            }
            guard movimiento.transferenciaPar == nil else { return false }
            return apartado.ingresos ? movimiento.importe > 0 : movimiento.importe < 0
        }
    }
}
