import EconoMyCore
import Foundation

/// Todo lo que calcula la pantalla de Presupuestos para un mes: cómo va cada límite y desde
/// qué mes hay datos. Se guarda en una `Memoria` y solo se repite cuando cambian los datos.
struct CalculosPresupuestos {
    /// Cómo va cada presupuesto en el mes, el más gastado primero.
    let estados: [EstadoPresupuesto]
    /// El mes de la transacción más antigua: hasta ahí se puede volver con las flechas.
    let primerMes: Mes

    init(
        cuentas: [Cuenta], movimientos: [Movimiento], categorias: [Categoria], presupuestos: [Presupuesto],
        mes: Mes, hoy: Date
    ) {
        let datos = DatosDeControl(cuentas: cuentas, movimientos: movimientos, categorias: categorias)
        let delMes: [EstadoPresupuesto] = Presupuestos.estado(
            de: presupuestos, mes: mes, movimientos: datos.personales,
            categorias: datos.categorias, hoy: hoy)
        estados = Self.ordenados(delMes, categorias: categorias)
        let fechas: [Date] = movimientos.map(\.fecha)
        let primera: Date? = fechas.min()
        primerMes = primera.map { Mes(contiene: $0) } ?? Mes(contiene: hoy)
    }
}

extension CalculosPresupuestos {
    /// Los presupuestos del más gastado al menos. Con la misma fracción va primero el de la
    /// categoría cuyo nombre va antes (comparación como en el Finder) y, si tampoco eso decide,
    /// el de menor identificador: así el orden no cambia de una vez a otra.
    static func ordenados(_ estados: [EstadoPresupuesto], categorias: [Categoria]) -> [EstadoPresupuesto] {
        let nombres = Dictionary(categorias.map { ($0.id, $0.nombre) }, uniquingKeysWith: { primero, _ in primero })
        return estados.sorted { a, b in
            if a.fraccion != b.fraccion { return a.fraccion > b.fraccion }
            let nombreA = nombres[a.presupuesto.categoriaID] ?? ""
            let nombreB = nombres[b.presupuesto.categoriaID] ?? ""
            switch nombreA.localizedStandardCompare(nombreB) {
            case .orderedAscending: return true
            case .orderedDescending: return false
            case .orderedSame: return a.presupuesto.id.uuidString < b.presupuesto.id.uuidString
            }
        }
    }

    /// Los cálculos de Presupuestos, repetidos solo si ha cambiado algo de lo que dependen.
    ///
    /// La firma incluye todo lo que lee el cálculo: el mes elegido, el día de hoy (los días
    /// que quedan y el mes en curso), las cuentas (cuáles son compartidas), las transacciones,
    /// las categorías (qué es gasto y las subcategorías) y los límites de los presupuestos.
    @MainActor
    static func de(
        cuentas: [CuentaGuardada], movimientos: [MovimientoGuardado], categorias: [CategoriaGuardada],
        presupuestos: [PresupuestoGuardado], mes: Mes, hoy: Date = .now,
        memoria: Memoria<CalculosPresupuestos>
    ) -> CalculosPresupuestos {
        let nucleo = (
            cuentas: cuentas.map(\.nucleo), movimientos: movimientos.map(\.nucleo),
            categorias: categorias.map(\.nucleo), presupuestos: presupuestos.map(\.nucleo))
        let firma = Firma.de(
            mes, Calendar.madrid.startOfDay(for: hoy), nucleo.cuentas, nucleo.movimientos,
            nucleo.categorias, nucleo.presupuestos)
        return memoria.valor(firma: firma) {
            CalculosPresupuestos(
                cuentas: nucleo.cuentas, movimientos: nucleo.movimientos, categorias: nucleo.categorias,
                presupuestos: nucleo.presupuestos, mes: mes, hoy: hoy)
        }
    }

    /// Lo que gastas de media en una categoría, para proponer el límite en el formulario.
    /// Depende de la categoría elegida, el día de hoy, las cuentas, las transacciones y las
    /// categorías; escribir en el campo del límite no cambia nada de eso, así que no se repite.
    @MainActor
    static func gastoMedio(
        de categoriaID: UUID, cuentas: [CuentaGuardada], movimientos: [MovimientoGuardado],
        categorias: [CategoriaGuardada], hoy: Date = .now, memoria: Memoria<GastoMedio?>
    ) -> GastoMedio? {
        let nucleo = (cuentas: cuentas.map(\.nucleo), movimientos: movimientos.map(\.nucleo), categorias: categorias.map(\.nucleo))
        let firma = Firma.de(
            categoriaID, Calendar.madrid.startOfDay(for: hoy), nucleo.cuentas, nucleo.movimientos, nucleo.categorias)
        return memoria.valor(firma: firma) {
            let datos = DatosDeControl(cuentas: nucleo.cuentas, movimientos: nucleo.movimientos, categorias: nucleo.categorias)
            return Presupuestos.gastoMedio(
                categoriaID: categoriaID, antesDe: Mes(contiene: hoy),
                movimientos: datos.personales, categorias: datos.categorias)
        }
    }
}
