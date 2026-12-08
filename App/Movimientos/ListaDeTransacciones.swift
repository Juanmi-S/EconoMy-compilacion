import EconoMyCore
import Foundation

/// Lo que enseña la lista de Transacciones: qué transacciones pasan y cómo se reparten por
/// días. Fuera de la vista para poder probarlo y cronometrarlo con miles de transacciones.
enum ListaDeTransacciones {
    /// Las transacciones que se ven. Al buscar se ignora el mes: se busca en todos. Las de las
    /// cuentas compartidas solo salen al filtrar por esa cuenta, igual que en los totales del mes.
    static func filtradas(
        _ movimientos: [MovimientoGuardado], mes: Mes, busqueda: String,
        filtros: FiltrosDeMovimientos, compartidas: Set<UUID>
    ) -> [MovimientoGuardado] {
        // Lo buscado se prepara una vez, no por cada transacción: se filtra a cada letra.
        let buscado = Busqueda.Palabras(busqueda)
        return movimientos.filter { movimiento in
            if buscado.vacias && !mes.contiene(movimiento.fecha) { return false }
            guard filtros.admite(
                cuentaID: movimiento.cuentaID, categoriaID: movimiento.categoriaID, importe: movimiento.importe,
                compartidas: compartidas)
            else { return false }
            // Sin distinguir tildes ni mayúsculas: «cafeteria» encuentra «Cafetería».
            return buscado.vacias
                || buscado.estan(enAlgunoDe: [movimiento.comercio, movimiento.conceptoOriginal, movimiento.nota])
        }
    }

    /// Las transacciones por días, del más reciente al más antiguo, en el orden en que llegan.
    static func porDias(_ movimientos: [MovimientoGuardado]) -> [GrupoDia] {
        let porDia = Dictionary(grouping: movimientos) { Calendar.madrid.startOfDay(for: $0.fecha) }
        return porDia.keys.sorted(by: >).map { GrupoDia(dia: $0, movimientos: porDia[$0] ?? []) }
    }
}
