import Foundation

/// Tipo de operación según el «concepto común» de la Norma 43 (cuaderno 43 de la AEB),
/// el código de dos cifras que los bancos españoles ponen a cada apunte.
public enum TipoOperacionBancaria: String, Codable, Sendable {
    case cheque, ingreso, recibo, transferencia, prestamo, remesa, valores, cajero, tarjeta
    case extranjero, devolucion, nomina, comisiones, anulacion, otros

    /// Concepto común de la Norma 43: de 01 a 17, 98 y 99.
    public init(conceptoComun codigo: Int) {
        switch codigo {
        case 1: self = .cheque
        case 2: self = .ingreso
        case 3: self = .recibo
        case 4: self = .transferencia
        case 5: self = .prestamo
        case 6: self = .remesa
        case 7, 8, 9: self = .valores
        case 11: self = .cajero
        case 12: self = .tarjeta
        case 13: self = .extranjero
        case 14: self = .devolucion
        case 15: self = .nomina
        case 16, 17: self = .comisiones
        case 98: self = .anulacion
        default: self = .otros
        }
    }
}

/// Una línea de un extracto bancario, tal como la da el banco.
public struct LineaExtracto: Equatable, Sendable {
    /// Fecha de la operación, a mediodía en hora de Madrid.
    public var fecha: Date
    public var fechaValor: Date?
    /// Negativo: cargo (sale dinero). Positivo: abono.
    public var importe: Decimal
    /// Texto del banco: "COMPRA TARJ. 5678 MERCADONA VALENCIA".
    public var concepto: String
    /// Saldo de la cuenta después de la operación, si el banco lo da.
    public var saldo: Decimal?
    /// Solo en la Norma 43, que clasifica cada apunte.
    public var tipo: TipoOperacionBancaria?

    public init(
        fecha: Date, fechaValor: Date? = nil, importe: Decimal, concepto: String,
        saldo: Decimal? = nil, tipo: TipoOperacionBancaria? = nil
    ) {
        self.fecha = fecha
        self.fechaValor = fechaValor
        self.importe = importe
        self.concepto = concepto
        self.saldo = saldo
        self.tipo = tipo
    }
}

/// El extracto de una cuenta: sus líneas, de la más antigua a la más reciente, y los saldos
/// si el formato los trae.
public struct Extracto: Equatable, Sendable {
    /// Cómo identifica el fichero la cuenta ("3058 0001 1234567890" en la Norma 43).
    public var cuenta: String?
    public var desde: Date?
    public var hasta: Date?
    public var saldoInicial: Decimal?
    public var saldoFinal: Decimal?
    public var lineas: [LineaExtracto]
    /// Lo que no cuadra o no se pudo leer, para enseñarlo antes de importar.
    public var avisos: [String]

    public init(
        cuenta: String? = nil, desde: Date? = nil, hasta: Date? = nil,
        saldoInicial: Decimal? = nil, saldoFinal: Decimal? = nil,
        lineas: [LineaExtracto] = [], avisos: [String] = []
    ) {
        self.cuenta = cuenta
        self.desde = desde
        self.hasta = hasta
        self.saldoInicial = saldoInicial
        self.saldoFinal = saldoFinal
        self.lineas = lineas
        self.avisos = avisos
    }
}

/// Fechas de los extractos: siempre a mediodía de Madrid, para que ningún cambio de huso
/// horario las mueva de día.
enum FechaBancaria {

    /// A mediodía. `nil` si el día no existe (31 de febrero) o el año queda fuera de `Cotas`.
    static func dia(_ año: Int, _ mes: Int, _ dia: Int, calendario: Calendar = .madrid) -> Date? {
        Cotas.fecha(año: año, mes: mes, dia: dia, calendario: calendario)
    }

    /// "31/12/2026", "31-12-26", "31.12.2026", "2026-12-31" y lo mismo con la hora detrás,
    /// separada por un espacio o por una «T» ("2026-12-31T10:00:00").
    static func leer(_ texto: String, calendario: Calendar = .madrid) -> Date? {
        let primera = texto.trimmingCharacters(in: .whitespaces)
            .split(whereSeparator: { $0 == " " || $0 == "T" }).first.map(String.init) ?? ""
        let partes = primera.split(whereSeparator: { $0 == "/" || $0 == "-" || $0 == "." }).map(String.init)
        guard partes.count == 3, partes.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              let a = Int(partes[0]), let b = Int(partes[1]), let c = Int(partes[2])
        else { return nil }
        if partes[0].count == 4 { return dia(a, b, c, calendario: calendario) }
        let año = partes[2].count == 2 ? 2000 + c : c
        return dia(año, b, a, calendario: calendario)
    }

    /// Días naturales entre dos fechas (sin signo), según el calendario de Madrid.
    static func dias(entre a: Date, y b: Date, calendario: Calendar = .madrid) -> Int {
        let inicioA = calendario.startOfDay(for: a)
        let inicioB = calendario.startOfDay(for: b)
        return abs(calendario.dateComponents([.day], from: inicioA, to: inicioB).day ?? 0)
    }

    /// El día de una fecha como número: días desde el 1 de enero de 1970 en la hora local. La
    /// resta de dos da los días naturales entre ellas, como `dias(entre:y:)`, pero sin preguntar
    /// al calendario: con miles de fechas, eso es lo que más tarda.
    static func numeroDeDia(_ fecha: Date, calendario: Calendar = .madrid) -> Int {
        let local = fecha.timeIntervalSince1970 + Double(calendario.timeZone.secondsFromGMT(for: fecha))
        return Int((local / 86_400).rounded(.down))
    }

    /// El día del mes (1–31) de un número de día, con el calendario gregoriano.
    static func diaDelMes(delDiaNumero dia: Int) -> Int {
        let z = dia + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let diaDeLaEra = z - era * 146_097
        let añoDeLaEra = (diaDeLaEra - diaDeLaEra / 1_460 + diaDeLaEra / 36_524 - diaDeLaEra / 146_096) / 365
        let diaDelAño = diaDeLaEra - (365 * añoDeLaEra + añoDeLaEra / 4 - añoDeLaEra / 100)
        let mes = (5 * diaDelAño + 2) / 153
        return diaDelAño - (153 * mes + 2) / 5 + 1
    }
}
