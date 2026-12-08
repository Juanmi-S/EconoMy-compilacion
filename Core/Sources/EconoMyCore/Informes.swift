import Foundation

/// Ingresos, gastos y ahorro de un rango de meses.
public struct ResumenPeriodo: Equatable, Sendable {
    public let rango: RangoDeMeses
    public let ingresos: Decimal
    public let gastos: Decimal

    public var ahorro: Decimal { ingresos - gastos }
    public var tasaDeAhorro: Decimal? { Clasificador.tasa(ahorro, sobre: ingresos) }
}

/// Gasto de una categoría en un periodo. `categoriaID == nil` agrupa lo que no tiene categoría.
public struct GastoCategoria: Identifiable, Equatable, Sendable {
    public let categoriaID: UUID?
    public let total: Decimal
    public let movimientos: Int
    public var id: UUID? { categoriaID }
}

public struct GastoComercio: Identifiable, Equatable, Sendable {
    public let comercio: String
    public let total: Decimal
    public let movimientos: Int
    public var id: String { comercio }
}

/// Gasto acumulado desde el día 1 hasta el final de `dia`.
public struct PuntoAcumulado: Equatable, Sendable {
    public let dia: Int
    public let acumulado: Decimal

    public init(dia: Int, acumulado: Decimal) {
        self.dia = dia
        self.acumulado = acumulado
    }
}

/// Reparto de los ingresos entre necesidades, caprichos y ahorro (la regla 50/30/20).
public struct RepartoPorGrupos: Equatable, Sendable {
    public let ingresos: Decimal
    public let necesidades: Decimal
    public let caprichos: Decimal
    /// Gastos en categorías del grupo "Ahorro" (por ejemplo, aportaciones a un plan de pensiones).
    public let ahorroEnCategorias: Decimal
    public let sinCategoria: Decimal

    public var gastos: Decimal { necesidades + caprichos + ahorroEnCategorias + sinCategoria }
    /// Lo que no se gastó más lo que se gastó en categorías de ahorro.
    public var ahorro: Decimal { ingresos - gastos + ahorroEnCategorias }

    /// Parte de los ingresos (0,5 = 50 %), con 4 decimales. `nil` si no hubo ingresos.
    public func fraccion(_ importe: Decimal) -> Decimal? { Clasificador.tasa(importe, sobre: ingresos) }
}

/// Cálculos de la pestaña Informes. Siguen las mismas reglas que el resumen del mes:
/// sin transferencias, y las devoluciones restan del gasto de su categoría.
public enum Informes {

    public static func resumen(
        de rango: RangoDeMeses,
        movimientos: [Movimiento],
        categorias: [Categoria] = [],
        calendario: Calendar = .madrid
    ) -> ResumenPeriodo {
        let deGasto = Clasificador.categoriasDeGasto(categorias)
        var ingresos = Decimal(0)
        var gastos = Decimal(0)
        for movimiento in dentro(rango, movimientos, calendario) {
            if let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto) {
                gastos += aporte
            } else if let ingreso = Clasificador.ingreso(movimiento, categoriasDeGasto: deGasto) {
                ingresos += ingreso
            }
        }
        return ResumenPeriodo(rango: rango, ingresos: ingresos, gastos: gastos)
    }

    /// Gasto por categoría, de mayor a menor. Solo categorías con gasto positivo.
    public static func gastosPorCategoria(
        en rango: RangoDeMeses,
        movimientos: [Movimiento],
        categorias: [Categoria],
        calendario: Calendar = .madrid
    ) -> [GastoCategoria] {
        let deGasto = Clasificador.categoriasDeGasto(categorias)
        var totales: [UUID?: (total: Decimal, movimientos: Int)] = [:]
        for movimiento in dentro(rango, movimientos, calendario) {
            guard let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto) else { continue }
            var actual = totales[movimiento.categoriaID] ?? (0, 0)
            actual.total += aporte
            if aporte > 0 { actual.movimientos += 1 }
            totales[movimiento.categoriaID] = actual
        }
        return totales
            .filter { $0.value.total > 0 }
            .map { GastoCategoria(categoriaID: $0.key, total: $0.value.total, movimientos: $0.value.movimientos) }
            .sorted { $0.total > $1.total }
    }

    /// Los comercios donde más se gasta, de mayor a menor. Agrupa sin distinguir mayúsculas.
    public static func principalesComercios(
        en rango: RangoDeMeses,
        movimientos: [Movimiento],
        categorias: [Categoria],
        limite: Int = 5,
        calendario: Calendar = .madrid
    ) -> [GastoComercio] {
        let deGasto = Clasificador.categoriasDeGasto(categorias)
        var totales: [String: (nombre: String, total: Decimal, movimientos: Int)] = [:]
        for movimiento in dentro(rango, movimientos, calendario) {
            guard let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto) else { continue }
            let nombre = (movimiento.comercio.isEmpty ? movimiento.conceptoOriginal : movimiento.comercio)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !nombre.isEmpty else { continue }
            let clave = nombre.lowercased()
            var actual = totales[clave] ?? (nombre, 0, 0)
            actual.total += aporte
            if aporte > 0 { actual.movimientos += 1 }
            totales[clave] = actual
        }
        return totales.values
            .filter { $0.total > 0 }
            .sorted { $0.total > $1.total }
            .prefix(limite)
            .map { GastoComercio(comercio: $0.nombre, total: $0.total, movimientos: $0.movimientos) }
    }

    /// Gasto acumulado día a día dentro de un mes. Si `hasta` cae dentro del mes, se corta en ese día.
    public static func gastoAcumulado(
        en mes: Mes,
        movimientos: [Movimiento],
        categorias: [Categoria],
        hasta: Date? = nil,
        calendario: Calendar = .madrid
    ) -> [PuntoAcumulado] {
        let deGasto = Clasificador.categoriasDeGasto(categorias)
        let diasDelMes = calendario.range(of: .day, in: .month, for: mes.inicio(calendario: calendario))?.count ?? 30
        var ultimoDia = diasDelMes
        if let hasta, mes.contiene(hasta, calendario: calendario) {
            ultimoDia = calendario.component(.day, from: hasta)
        }

        var porDia = [Decimal](repeating: 0, count: diasDelMes + 1)
        for movimiento in dentro(RangoDeMeses(mes: mes), movimientos, calendario) {
            guard let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto) else { continue }
            porDia[calendario.component(.day, from: movimiento.fecha)] += aporte
        }

        var acumulado = Decimal(0)
        return (1...ultimoDia).map { dia in
            acumulado += porDia[dia]
            return PuntoAcumulado(dia: dia, acumulado: acumulado)
        }
    }

    public static func reparto(
        en rango: RangoDeMeses,
        movimientos: [Movimiento],
        categorias: [Categoria],
        calendario: Calendar = .madrid
    ) -> RepartoPorGrupos {
        let deGasto = Clasificador.categoriasDeGasto(categorias)
        let grupoDe = Dictionary(categorias.map { ($0.id, $0.grupo) }, uniquingKeysWith: { primero, _ in primero })
        var ingresos = Decimal(0), necesidades = Decimal(0), caprichos = Decimal(0)
        var ahorro = Decimal(0), sinCategoria = Decimal(0)

        for movimiento in dentro(rango, movimientos, calendario) {
            if let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto) {
                switch movimiento.categoriaID.flatMap({ grupoDe[$0] }) {
                case .necesidades: necesidades += aporte
                case .caprichos: caprichos += aporte
                case .ahorro: ahorro += aporte
                case .ingresos, nil: sinCategoria += aporte
                }
            } else if let ingreso = Clasificador.ingreso(movimiento, categoriasDeGasto: deGasto) {
                ingresos += ingreso
            }
        }
        return RepartoPorGrupos(
            ingresos: ingresos, necesidades: necesidades, caprichos: caprichos,
            ahorroEnCategorias: ahorro, sinCategoria: sinCategoria)
    }

    private static func dentro(_ rango: RangoDeMeses, _ movimientos: [Movimiento], _ calendario: Calendar) -> [Movimiento] {
        let (desde, hasta) = rango.limites(calendario: calendario)
        return movimientos.filter { $0.fecha >= desde && $0.fecha < hasta }
    }
}
