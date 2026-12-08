import Foundation

/// Reglas comunes para decidir si un movimiento es ingreso, gasto o ninguna de las dos cosas.
/// Las usan el resumen del mes y todos los informes, para que las cifras coincidan.
enum Clasificador {

    /// Las categorías de gasto y las de ingresos. Una categoría que no está en ninguna (borrada,
    /// o no pasada) no cambia nada: el signo del importe manda.
    struct ClasesDeCategoria {
        let gasto: Set<UUID>
        let ingresos: Set<UUID>

        func contains(_ id: UUID) -> Bool { gasto.contains(id) }
    }

    static func categoriasDeGasto(_ categorias: [Categoria]) -> ClasesDeCategoria {
        ClasesDeCategoria(
            gasto: Set(categorias.filter { !$0.esIngreso }.map(\.id)),
            ingresos: Set(categorias.filter { $0.esIngreso }.map(\.id)))
    }

    /// Lo que el movimiento suma al gasto: positivo si es un gasto, negativo si es la
    /// devolución de un gasto (importe positivo en una categoría de gasto) y `nil` si es
    /// un ingreso, un cargo que resta de un ingreso (importe negativo en una categoría de
    /// ingresos: una regularización de la nómina) o una transferencia entre cuentas propias.
    static func aporteAlGasto(_ movimiento: Movimiento, categoriasDeGasto clases: ClasesDeCategoria) -> Decimal? {
        guard !movimiento.esTransferencia else { return nil }
        if movimiento.importe < 0 {
            if let categoria = movimiento.categoriaID, clases.ingresos.contains(categoria) { return nil }
            return -movimiento.importe
        }
        if let categoria = movimiento.categoriaID, clases.gasto.contains(categoria) {
            return -movimiento.importe
        }
        return nil
    }

    /// El importe si el movimiento es un ingreso (negativo si es un cargo en una categoría de
    /// ingresos, que lo resta); `nil` en cualquier otro caso.
    static func ingreso(_ movimiento: Movimiento, categoriasDeGasto clases: ClasesDeCategoria) -> Decimal? {
        guard !movimiento.esTransferencia, movimiento.importe != 0 else { return nil }
        if movimiento.importe < 0 {
            guard let categoria = movimiento.categoriaID, clases.ingresos.contains(categoria) else { return nil }
            return movimiento.importe
        }
        if let categoria = movimiento.categoriaID, clases.gasto.contains(categoria) { return nil }
        return movimiento.importe
    }

    /// ahorro / ingresos con 4 decimales; `nil` si no hay ingresos.
    static func tasa(_ ahorro: Decimal, sobre ingresos: Decimal) -> Decimal? {
        guard ingresos > 0 else { return nil }
        var fraccion = ahorro / ingresos
        var redondeada = Decimal()
        NSDecimalRound(&redondeada, &fraccion, 4, .plain)
        return redondeada
    }
}
