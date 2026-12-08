import Foundation

/// Gasto de una categoría en una cuenta compartida y la parte que corresponde al usuario.
public struct GastoCompartido: Identifiable, Equatable, Sendable {
    public let categoriaID: UUID?
    public let total: Decimal
    public let tuParte: Decimal
    public var id: UUID? { categoriaID }
}

/// Un mes de una cuenta compartida: lo que aportó cada uno, el reparto y los gastos.
public struct ResumenCompartido: Equatable, Sendable {
    public let mes: Mes
    public let aportacionPropia: Decimal
    public let aportacionPareja: Decimal
    /// Parte del usuario (0,6 = 60 %), con 4 decimales. Es para enseñarla: las partes en euros
    /// se calculan con la proporción exacta, no con esta cifra redondeada.
    public let fraccionPropia: Decimal
    /// `true` si el reparto es un porcentaje fijo y no sale de las aportaciones.
    public let esFijo: Bool
    public let gastos: [GastoCompartido]

    public var totalGastos: Decimal { gastos.reduce(Decimal(0)) { $0 + $1.total } }
    public var tuParte: Decimal { gastos.reduce(Decimal(0)) { $0 + $1.tuParte } }
}

/// Cuentas conjuntas con la pareja (decisión de diseño: el reparto sale de lo que aporta
/// cada uno cada mes, y lo que el usuario aporta ya cuenta como gasto suyo).
public enum CuentasCompartidas {

    public static func resumen(
        de cuenta: Cuenta, mes: Mes, movimientos: [Movimiento], categorias: [Categoria],
        calendario: Calendar = .madrid
    ) -> ResumenCompartido {
        let delMes = movimientos.filter { $0.cuentaID == cuenta.id && mes.contiene($0.fecha, calendario: calendario) }
        let propia = delMes.filter { $0.aportante == .yo && $0.importe > 0 }.reduce(Decimal(0)) { $0 + $1.importe }
        let pareja = delMes.filter { $0.aportante == .pareja && $0.importe > 0 }.reduce(Decimal(0)) { $0 + $1.importe }

        // La proporción exacta, como quebrado: con 1000 y 2000 aportados es 1000/3000, no 0,3333.
        let parte: Decimal
        let todo: Decimal
        if let fijo = cuenta.porcentajePropio {
            parte = min(max(fijo, 0), 1)
            todo = 1
        } else if propia + pareja > 0 {
            parte = propia
            todo = propia + pareja
        } else {
            parte = 1
            todo = 2
        }
        let fraccion = cuenta.porcentajePropio != nil ? parte : Clasificador.tasa(parte, sobre: todo) ?? Decimal(1) / 2
        /// Lo que le toca al usuario de un importe: se multiplica antes de dividir y solo se
        /// redondea el resultado.
        func loSuyo(de importe: Decimal) -> Decimal { Dinero.redondear(importe * parte / todo) }

        let deGasto = Clasificador.categoriasDeGasto(categorias)
        var porCategoria: [UUID?: Decimal] = [:]
        for movimiento in delMes where movimiento.aportante == nil {
            guard let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto) else { continue }
            porCategoria[movimiento.categoriaID, default: 0] += aporte
        }
        var gastos = porCategoria
            .filter { $0.value > 0 }
            .map { GastoCompartido(categoriaID: $0.key, total: $0.value, tuParte: loSuyo(de: $0.value)) }
            .sorted { ($0.total, $0.categoriaID?.uuidString ?? "") > ($1.total, $1.categoriaID?.uuidString ?? "") }
        // Cada categoría se redondea por su cuenta y la suma puede irse de lo que te toca del
        // total. Se reparten los céntimos con el método del mayor resto: cada categoría se queda
        // con los céntimos enteros de su parte exacta, y los que faltan hasta el total van a las
        // que más se quedaron por redondear hacia abajo. Ninguna se desvía un céntimo o más.
        let delTotal = loSuyo(de: gastos.reduce(Decimal(0)) { $0 + $1.total })
        let sumaDePartes = gastos.reduce(Decimal(0)) { $0 + $1.tuParte }
        if delTotal != sumaDePartes {
            var centimos: [Decimal] = []
            var restos: [(indice: Int, resto: Decimal)] = []
            for (indice, gasto) in gastos.enumerated() {
                let exacta = gasto.total * parte / todo * 100
                var entrada = exacta
                var abajo = Decimal()
                NSDecimalRound(&abajo, &entrada, 0, .down)
                centimos.append(abajo)
                restos.append((indice, exacta - abajo))
            }
            var faltan = NSDecimalNumber(decimal: delTotal * 100 - centimos.reduce(Decimal(0), +)).intValue
            restos.sort { ($0.resto, $1.indice) > ($1.resto, $0.indice) }
            var vuelta = 0
            while faltan > 0, !restos.isEmpty {
                centimos[restos[vuelta % restos.count].indice] += 1
                faltan -= 1
                vuelta += 1
            }
            gastos = zip(gastos, centimos).map { gasto, centimos in
                GastoCompartido(categoriaID: gasto.categoriaID, total: gasto.total, tuParte: centimos / 100)
            }
        }

        return ResumenCompartido(
            mes: mes, aportacionPropia: propia, aportacionPareja: pareja,
            fraccionPropia: fraccion, esFijo: cuenta.porcentajePropio != nil, gastos: gastos)
    }

    /// El movimiento del extracto que ya recoge una aportación que se va a apuntar a mano: del
    /// mismo importe, en esa cuenta, con 3 días o menos de diferencia y traído por el banco.
    /// Si existe, la aportación no se crea otra vez: se marca ese (si no, contaría dos veces).
    ///
    /// `importe` lleva su signo: positivo para la entrada en la cuenta compartida, negativo
    /// para la salida de la cuenta propia.
    public static func yaEnElExtracto(
        importe: Decimal, fecha: Date, cuentaID: UUID, movimientos: [Movimiento],
        margenDias: Int = 3, calendario: Calendar = .madrid
    ) -> Movimiento? {
        movimientos
            .filter { movimiento in
                movimiento.cuentaID == cuentaID && movimiento.importe == importe
                    && movimiento.respaldoBancario != nil
                    && movimiento.aportante == nil && !movimiento.esTransferencia
                    && movimiento.origenCategoria != .usuario
            }
            .map { (movimiento: $0, dias: FechaBancaria.dias(entre: $0.fecha, y: fecha, calendario: calendario)) }
            .filter { $0.dias <= margenDias }
            .min { ($0.dias, $0.movimiento.fecha) < ($1.dias, $1.movimiento.fecha) }?
            .movimiento
    }

    /// Las cuentas y movimientos que cuentan para los números personales: sin las cuentas
    /// compartidas, cuyo dinero ya contó como gasto al aportarlo.
    public static func personales(cuentas: [Cuenta], movimientos: [Movimiento]) -> (cuentas: [Cuenta], movimientos: [Movimiento]) {
        let compartidas = Set(cuentas.filter(\.compartida).map(\.id))
        guard !compartidas.isEmpty else { return (cuentas, movimientos) }
        return (
            cuentas.filter { !$0.compartida },
            movimientos.filter { movimiento in movimiento.cuentaID.map { !compartidas.contains($0) } ?? true })
    }
}
