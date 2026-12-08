import Foundation

/// Saldo de cada cuenta y patrimonio neto en cualquier fecha.
///
/// El saldo inicial de una cuenta es el que tenía en el instante `fechaSaldoInicial`, con su
/// hora: lo que pasa después lo mueve, aunque sea el mismo día (el café de las 11:00 baja el
/// saldo que apuntaste a las 10:00). Lo de antes ya estaba contado.
///
/// Una línea de extracto no tiene hora, solo día. Si es del mismo día que el saldo inicial se
/// da por incluida en él: el saldo que se copia del banco ya cuenta lo que el banco tenía
/// apuntado ese día.
public enum Saldos {

    /// Saldo de la cuenta al final del día de `fecha`.
    /// Funciona también hacia atrás: antes de la fecha inicial, deshace los movimientos.
    public static func saldo(
        de cuenta: Cuenta,
        movimientos: [Movimiento],
        al fecha: Date,
        calendario: Calendar = .madrid
    ) -> Decimal {
        let diaInicial = calendario.startOfDay(for: cuenta.fechaSaldoInicial)
        let diaFecha = calendario.startOfDay(for: fecha)
        let haciaDelante = diaFecha >= diaInicial
        var total = Decimal(0)
        for movimiento in movimientos where movimiento.cuentaID == cuenta.id {
            // El día de cada movimiento se calcula una sola vez: preguntar al calendario es lo caro.
            let dia = calendario.startOfDay(for: movimiento.fecha)
            let incluido = movimiento.origen == .importacion ? dia <= diaInicial : movimiento.fecha <= cuenta.fechaSaldoInicial
            if haciaDelante {
                if !incluido && dia <= diaFecha { total += movimiento.importe }
            } else if incluido && dia > diaFecha {
                total += movimiento.importe
            }
        }
        return haciaDelante ? cuenta.saldoInicial + total : cuenta.saldoInicial - total
    }

    /// ¿Estaba ya contado en el saldo inicial de la cuenta algo ocurrido en `fecha`?
    /// `soloDia`: de lo ocurrido se sabe el día pero no la hora (una línea de extracto).
    static func yaIncluido(_ fecha: Date, soloDia: Bool, en cuenta: Cuenta, calendario: Calendar = .madrid) -> Bool {
        if soloDia {
            return calendario.startOfDay(for: fecha) <= calendario.startOfDay(for: cuenta.fechaSaldoInicial)
        }
        return fecha <= cuenta.fechaSaldoInicial
    }

    /// El instante al que se refiere un saldo que el usuario fecha en `dia`: si es hoy, ahora
    /// mismo (el saldo que ve en la app del banco); si es otro día, el cierre de ese día.
    public static func instanteDelSaldo(elDia dia: Date, ahora: Date, calendario: Calendar = .madrid) -> Date {
        if calendario.isDate(dia, inSameDayAs: ahora) { return ahora }
        let inicio = calendario.startOfDay(for: dia)
        let siguiente = calendario.date(byAdding: .day, value: 1, to: inicio) ?? inicio.addingTimeInterval(86_400)
        return siguiente.addingTimeInterval(-1)
    }

    /// Suma de los saldos de todas las cuentas no archivadas. Los préstamos restan
    /// porque su saldo es negativo.
    public static func patrimonioNeto(
        cuentas: [Cuenta],
        movimientos: [Movimiento],
        al fecha: Date,
        calendario: Calendar = .madrid
    ) -> Decimal {
        let porCuenta = Dictionary(grouping: movimientos, by: \.cuentaID)
        return cuentas
            .filter { !$0.archivada }
            .reduce(Decimal(0)) { total, cuenta in
                total + saldo(de: cuenta, movimientos: porCuenta[cuenta.id] ?? [], al: fecha, calendario: calendario)
            }
    }

}

/// El inicio del día de muchas fechas seguidas sin preguntar al calendario por cada una: una
/// vez conocido el día de una fecha (de su inicio a su fin), todas las demás de ese día salen de
/// una búsqueda. Da lo mismo que `Calendar.startOfDay(for:)`, también en los días de cambio de hora.
private struct InicioDeDiaEnMemoria {
    let calendario: Calendar
    /// Los días conocidos, por el día UTC en el que empiezan o terminan (un día local toca como
    /// mucho tres días UTC).
    private var porDiaUTC: [Int: [DateInterval]] = [:]

    init(calendario: Calendar) {
        self.calendario = calendario
    }

    mutating func de(_ fecha: Date) -> Date {
        let clave = Self.diaUTC(fecha)
        if let intervalos = porDiaUTC[clave] {
            for intervalo in intervalos where fecha >= intervalo.start && fecha < intervalo.end {
                return intervalo.start
            }
        }
        // El calendario es quien dice dónde empieza el día; si no sabe, se le pregunta como siempre.
        guard let intervalo = calendario.dateInterval(of: .day, for: fecha),
              intervalo.start <= fecha, fecha < intervalo.end
        else { return calendario.startOfDay(for: fecha) }
        for dia in Self.diaUTC(intervalo.start)...Self.diaUTC(intervalo.end.addingTimeInterval(-1)) {
            porDiaUTC[dia, default: []].append(intervalo)
        }
        return intervalo.start
    }

    private static func diaUTC(_ fecha: Date) -> Int {
        Int((fecha.timeIntervalSince1970 / 86_400).rounded(.down))
    }
}

/// Los saldos de varias cuentas en cualquier día, preparados una sola vez: cada pregunta («¿cuánto
/// había el 30 de junio?») cuesta una búsqueda en vez de recorrer todas las transacciones. Da el
/// mismo resultado que `Saldos.saldo(de:movimientos:al:)`; sirve a quien necesita muchos saldos
/// de las mismas transacciones (la evolución del patrimonio pide 13).
public struct SaldosAlDia: Sendable {
    /// Lo de una cuenta: sus movimientos por día, con la suma acumulada.
    private struct Preparada: Sendable {
        let saldoInicial: Decimal
        let diaInicial: Date
        /// Lo ocurrido después del saldo inicial: días ordenados y lo que suman hasta cada uno.
        let diasPosteriores: [Date]
        let acumuladoPosterior: [Decimal]
        /// Lo ya contado en el saldo inicial: días ordenados y lo que suman desde cada uno hasta el final.
        let diasIncluidos: [Date]
        let acumuladoDesdeElFinal: [Decimal]
    }

    private let porCuenta: [UUID: Preparada]
    private let calendario: Calendar

    public init(cuentas: [Cuenta], movimientos: [Movimiento], calendario: Calendar = .madrid) {
        self.calendario = calendario
        let agrupados = Dictionary(grouping: movimientos, by: \.cuentaID)
        var inicios = InicioDeDiaEnMemoria(calendario: calendario)
        var preparadas: [UUID: Preparada] = [:]
        for cuenta in cuentas where preparadas[cuenta.id] == nil {
            let diaInicial = calendario.startOfDay(for: cuenta.fechaSaldoInicial)
            var posteriores: [(dia: Date, importe: Decimal)] = []
            var incluidos: [(dia: Date, importe: Decimal)] = []
            for movimiento in agrupados[cuenta.id] ?? [] {
                let dia = inicios.de(movimiento.fecha)
                let incluido = movimiento.origen == .importacion ? dia <= diaInicial : movimiento.fecha <= cuenta.fechaSaldoInicial
                if incluido {
                    incluidos.append((dia, movimiento.importe))
                } else {
                    posteriores.append((dia, movimiento.importe))
                }
            }
            posteriores.sort { $0.dia < $1.dia }
            incluidos.sort { $0.dia < $1.dia }
            var acumulado = Decimal(0)
            let hacia: [Decimal] = posteriores.map { acumulado += $0.importe; return acumulado }
            var restante = Decimal(0)
            var desde: [Decimal] = []
            desde.reserveCapacity(incluidos.count)
            for elemento in incluidos.reversed() {
                restante += elemento.importe
                desde.append(restante)
            }
            preparadas[cuenta.id] = Preparada(
                saldoInicial: cuenta.saldoInicial, diaInicial: diaInicial,
                diasPosteriores: posteriores.map(\.dia), acumuladoPosterior: hacia,
                diasIncluidos: incluidos.map(\.dia), acumuladoDesdeElFinal: Array(desde.reversed()))
        }
        porCuenta = preparadas
    }

    /// Saldo de la cuenta al final del día de `fecha`, sin inversiones. Una cuenta que no se
    /// pasó al crear esto no tiene movimientos: vale su saldo inicial.
    public func saldo(de cuenta: Cuenta, al fecha: Date) -> Decimal {
        guard let datos = porCuenta[cuenta.id] else { return cuenta.saldoInicial }
        let diaFecha = calendario.startOfDay(for: fecha)
        if diaFecha >= datos.diaInicial {
            // Los posteriores con día <= diaFecha: los primeros `cuantos`.
            let cuantos = Self.primerIndice(de: datos.diasPosteriores) { $0 > diaFecha }
            return datos.saldoInicial + (cuantos == 0 ? 0 : datos.acumuladoPosterior[cuantos - 1])
        }
        // Los incluidos con día > diaFecha: desde el primero que lo cumple hasta el final.
        let desde = Self.primerIndice(de: datos.diasIncluidos) { $0 > diaFecha }
        return datos.saldoInicial - (desde == datos.diasIncluidos.count ? 0 : datos.acumuladoDesdeElFinal[desde])
    }

    /// El primer índice cuyo elemento cumple `cumple` en una lista ordenada (el último + 1 si ninguno).
    private static func primerIndice(de dias: [Date], donde cumple: (Date) -> Bool) -> Int {
        var bajo = 0
        var alto = dias.count
        while bajo < alto {
            let medio = (bajo + alto) / 2
            if cumple(dias[medio]) { alto = medio } else { bajo = medio + 1 }
        }
        return bajo
    }
}
