import Foundation

/// Ingresos, gastos y ahorro de un mes (PRD, INI-2).
public struct ResumenMes: Equatable, Sendable {
    public let mes: Mes
    /// Positivo.
    public let ingresos: Decimal
    /// Positivo. Las devoluciones en categorías de gasto lo reducen.
    public let gastos: Decimal

    public var ahorro: Decimal { ingresos - gastos }

    /// Ahorro / ingresos como fracción (0,25 = 25 %), con 4 decimales.
    /// `nil` si no hubo ingresos.
    public var tasaDeAhorro: Decimal? { Clasificador.tasa(ahorro, sobre: ingresos) }
}

public enum CalculadoraDelMes {

    /// Resume los movimientos de un mes.
    ///
    /// - Las transferencias entre cuentas propias no cuentan.
    /// - Un importe positivo es un ingreso, salvo que su categoría sea de gasto:
    ///   entonces es una devolución y resta de los gastos.
    public static func resumen(
        de mes: Mes,
        movimientos: [Movimiento],
        categorias: [Categoria] = [],
        calendario: Calendar = .madrid
    ) -> ResumenMes {
        let periodo = Informes.resumen(
            de: RangoDeMeses(mes: mes), movimientos: movimientos, categorias: categorias, calendario: calendario)
        return ResumenMes(mes: mes, ingresos: periodo.ingresos, gastos: periodo.gastos)
    }
}
