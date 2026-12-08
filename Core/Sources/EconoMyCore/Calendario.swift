import Foundation

extension Calendar {
    /// Calendario de la app: gregoriano, hora de Madrid y semanas que empiezan en lunes.
    /// Todos los cálculos por día o por mes lo usan, para que un pago a las 00:30
    /// del día 1 cuente en el mes que empieza y no en el anterior.
    public static let madrid: Calendar = {
        var calendario = Calendar(identifier: .gregorian)
        if let zona = TimeZone(identifier: "Europe/Madrid") {
            calendario.timeZone = zona
        }
        calendario.locale = Locale(identifier: "es_ES")
        calendario.firstWeekday = 2
        return calendario
    }()
}

/// Los meses de los que hay datos enteros, que son los que valen para una media.
///
/// Si los datos empiezan pasado el día 5, el primer mes está a medias y no cuenta: con datos
/// desde el día 25, ese mes parecería cinco veces más barato que los demás.
public enum MesesEnteros {
    /// El último día en el que pueden empezar los datos para que el primer mes cuente.
    public static let margen = 5

    /// El primer mes que cuenta entero.
    public static func primero(conDatosDesde primerDato: Date, calendario: Calendar = .madrid) -> Mes {
        let mes = Mes(contiene: primerDato, calendario: calendario)
        return calendario.component(.day, from: primerDato) > margen ? mes.siguiente : mes
    }

    /// Los meses enteros anteriores a `mes`, del más reciente al más antiguo, como mucho `maximo`.
    public static func anteriores(
        a mes: Mes, primerDato: Date?, maximo: Int, calendario: Calendar = .madrid
    ) -> [Mes] {
        guard let primerDato else { return [] }
        let primerMes = primero(conDatosDesde: primerDato, calendario: calendario)
        var meses: [Mes] = []
        var actual = mes.anterior
        while meses.count < maximo && actual >= primerMes {
            meses.append(actual)
            actual = actual.anterior
        }
        return meses
    }
}

/// Un mes concreto del calendario, por ejemplo noviembre de 2026.
public struct Mes: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let año: Int
    /// De 1 (enero) a 12 (diciembre).
    public let numero: Int

    public init(año: Int, numero: Int) {
        precondition((1...12).contains(numero), "El mes debe estar entre 1 y 12")
        self.año = año
        self.numero = numero
    }

    /// Lo que se guarda en disco: el año y el número, como siempre. Un mes imposible (el 13, el 0
    /// o un año que el calendario no sabe situar) es un error de decodificación y no un valor que
    /// luego cierra la app en el `precondition` o al hacer cuentas con él.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let año = try c.decode(Int.self, forKey: .año)
        let numero = try c.decode(Int.self, forKey: .numero)
        guard (1...12).contains(numero) else {
            throw DecodingError.dataCorruptedError(
                forKey: .numero, in: c, debugDescription: "El mes debe estar entre 1 y 12, no \(numero)")
        }
        guard Self.añosDelCalendario.contains(año) else {
            throw DecodingError.dataCorruptedError(
                forKey: .año, in: c, debugDescription: "El año \(año) queda fuera del calendario")
        }
        self.año = año
        self.numero = numero
    }

    /// El mes al que pertenece una fecha.
    public init(contiene fecha: Date, calendario: Calendar = .madrid) {
        let componentes = calendario.dateComponents([.year, .month], from: fecha)
        self.init(año: componentes.year ?? 1970, numero: componentes.month ?? 1)
    }

    public var siguiente: Mes {
        numero == 12 ? Mes(año: año + 1, numero: 1) : Mes(año: año, numero: numero + 1)
    }

    public var anterior: Mes {
        numero == 1 ? Mes(año: año - 1, numero: 12) : Mes(año: año, numero: numero - 1)
    }

    /// El mes que queda `meses` meses después (o antes, si es negativo).
    public func desplazado(_ meses: Int) -> Mes {
        let total = año * 12 + (numero - 1) + meses
        var nuevoAño = total / 12
        var resto = total % 12
        if resto < 0 {
            resto += 12
            nuevoAño -= 1
        }
        return Mes(año: nuevoAño, numero: resto + 1)
    }

    /// Primer instante del mes. Un año que el calendario no sabe situar (miles de millones)
    /// queda en el extremo del tiempo que le toca: no hay nada en él, pero la app no se cierra.
    public func inicio(calendario: Calendar = .madrid) -> Date {
        guard Self.añosDelCalendario.contains(año),
              let fecha = calendario.date(from: DateComponents(year: año, month: numero, day: 1))
        else { return año < 1 ? .distantPast : .distantFuture }
        return fecha
    }

    /// Fuera de aquí, `Calendar` falla o tarda: son los años entre los dos extremos de `Date`.
    static let añosDelCalendario = 1...4000

    /// `true` si la fecha cae dentro del mes (desde su primer instante hasta antes del mes siguiente).
    public func contiene(_ fecha: Date, calendario: Calendar = .madrid) -> Bool {
        fecha >= inicio(calendario: calendario) && fecha < siguiente.inicio(calendario: calendario)
    }

    public static func < (a: Mes, b: Mes) -> Bool {
        (a.año, a.numero) < (b.año, b.numero)
    }

    /// "2026-11"
    public var description: String {
        let mes = numero < 10 ? "0\(numero)" : "\(numero)"
        return "\(año)-\(mes)"
    }
}
