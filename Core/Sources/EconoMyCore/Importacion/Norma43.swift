import Foundation

public enum ErrorNorma43: Error, Equatable {
    case vacio
    /// Hay apuntes antes de la cabecera de cuenta (registro 11).
    case sinCabecera
    case registroInvalido(linea: Int, motivo: String)
}

/// Lector de extractos en Norma 43 (cuaderno 43 de la AEB), el formato estándar de la banca
/// española. Cada registro ocupa 80 caracteres y empieza por su tipo:
///
/// - 11: cabecera de cuenta (cuenta, fechas, saldo inicial)
/// - 22: apunte (fechas, concepto común, debe o haber, importe, referencias)
/// - 23: texto del concepto del apunte anterior (hasta 5 por apunte)
/// - 24: equivalencia de divisa (se ignora)
/// - 33: final de cuenta (número y total de cargos y abonos, saldo final)
/// - 88: fin de fichero
public enum Norma43 {

    public static func leer(_ datos: Data) throws -> [Extracto] {
        guard let texto = String(data: datos, encoding: .utf8) ?? String(data: datos, encoding: .isoLatin1) else {
            throw ErrorNorma43.vacio
        }
        return try leer(texto: texto)
    }

    public static func leer(texto: String) throws -> [Extracto] {
        let registros = separar(texto)
        guard !registros.isEmpty else { throw ErrorNorma43.vacio }

        var extractos: [Extracto] = []
        var actual: Extracto?
        var saldo: Decimal?
        var pendiente: ApuntePendiente?

        func cerrarApunte() {
            guard let apunte = pendiente else { return }
            actual?.lineas.append(apunte.linea())
            pendiente = nil
        }

        func cerrarCuenta() {
            cerrarApunte()
            if let cuenta = actual { extractos.append(cuenta) }
            actual = nil
        }

        for (indice, texto) in registros.enumerated() {
            let numero = indice + 1
            let r = Registro(texto)
            switch r.texto(1, 2) {
            case "11":
                cerrarCuenta()
                guard let desde = r.fecha(21), let hasta = r.fecha(27), let inicial = r.importe(34) else {
                    throw ErrorNorma43.registroInvalido(linea: numero, motivo: "cabecera de cuenta con fechas o saldo ilegibles o fuera de lo razonable")
                }
                let saldoInicial = r.texto(33, 33) == "1" ? -inicial : inicial
                actual = Extracto(
                    cuenta: "\(r.texto(3, 6)) \(r.texto(7, 10)) \(r.texto(11, 20))",
                    desde: desde, hasta: hasta, saldoInicial: saldoInicial)
                saldo = saldoInicial

            case "22":
                guard actual != nil else { throw ErrorNorma43.sinCabecera }
                cerrarApunte()
                guard let fecha = r.fecha(11), let valor = r.importe(29) else {
                    throw ErrorNorma43.registroInvalido(linea: numero, motivo: "movimiento con fecha o importe ilegibles o fuera de lo razonable")
                }
                let importe = r.texto(28, 28) == "1" ? -valor : valor
                saldo = saldo.map { $0 + importe }
                pendiente = ApuntePendiente(
                    fecha: fecha, fechaValor: r.fecha(17), importe: importe, saldo: saldo,
                    tipo: Int(r.texto(23, 24)).map(TipoOperacionBancaria.init(conceptoComun:)),
                    referencias: [r.texto(65, 80), r.texto(53, 64)])

            case "23":
                guard pendiente != nil else {
                    actual?.avisos.append("Línea \(numero): texto de concepto sin movimiento delante. Se ignora.")
                    continue
                }
                pendiente?.textos.append(r.texto(5, 42))
                pendiente?.textos.append(r.texto(43, 80))

            case "24":
                continue

            case "33":
                guard actual != nil else { throw ErrorNorma43.sinCabecera }
                cerrarApunte()
                comprobarFinal(r, en: &actual, saldoCalculado: saldo)
                cerrarCuenta()
                saldo = nil

            case "88":
                cerrarCuenta()

            default:
                actual?.avisos.append("Línea \(numero): registro «\(r.texto(1, 2))» desconocido. Se ignora.")
            }
        }
        cerrarCuenta()
        guard !extractos.isEmpty else { throw ErrorNorma43.sinCabecera }
        return extractos
    }

    /// Compara el registro 33 con lo leído y apunta lo que no cuadra.
    private static func comprobarFinal(_ r: Registro, en extracto: inout Extracto?, saldoCalculado: Decimal?) {
        guard var cuenta = extracto else { return }
        let cargos = cuenta.lineas.filter { $0.importe < 0 }
        let abonos = cuenta.lineas.filter { $0.importe > 0 }
        let totalCargos = cargos.reduce(Decimal(0)) { $0 - $1.importe }
        let totalAbonos = abonos.reduce(Decimal(0)) { $0 + $1.importe }

        if let numero = Int(r.texto(21, 25)), let total = r.importe(26),
           numero != cargos.count || total != totalCargos {
            cuenta.avisos.append(
                "El banco indica \(numero) cargos por \(Dinero.formatear(total)) y se han leído \(cargos.count) por \(Dinero.formatear(totalCargos)).")
        }
        if let numero = Int(r.texto(40, 44)), let total = r.importe(45),
           numero != abonos.count || total != totalAbonos {
            cuenta.avisos.append(
                "El banco indica \(numero) abonos por \(Dinero.formatear(total)) y se han leído \(abonos.count) por \(Dinero.formatear(totalAbonos)).")
        }
        if let final = r.importe(60) {
            let saldoFinal = r.texto(59, 59) == "1" ? -final : final
            cuenta.saldoFinal = saldoFinal
            if let calculado = saldoCalculado, calculado != saldoFinal {
                cuenta.avisos.append(
                    "El saldo final del banco es \(Dinero.formatear(saldoFinal)) y sumando sus movimientos sale \(Dinero.formatear(calculado)).")
            }
        }
        extracto = cuenta
    }

    /// Un registro por línea. Algunos bancos no ponen saltos de línea: entonces se corta cada
    /// 80 caracteres (con el último registro posiblemente más corto).
    static func separar(_ texto: String) -> [String] {
        var limpio = texto
        if limpio.hasPrefix("\u{FEFF}") { limpio.removeFirst() }
        let lineas = limpio.split(whereSeparator: \.isNewline)
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        // Una sola línea de más de 80 caracteres que empieza por la cabecera («11»): son todos los
        // registros seguidos. El último puede venir sin el relleno final, así que no hace falta
        // que la longitud sea múltiplo de 80.
        if lineas.count == 1, let unica = lineas.first, unica.count > 80,
           unica.count % 80 == 0 || unica.hasPrefix("11") {
            let caracteres = Array(unica)
            return stride(from: 0, to: caracteres.count, by: 80).map { String(caracteres[$0..<min($0 + 80, caracteres.count)]) }
        }
        return lineas
    }
}

/// Un apunte (registro 22) a la espera de sus textos (registros 23).
private struct ApuntePendiente {
    let fecha: Date
    let fechaValor: Date?
    let importe: Decimal
    let saldo: Decimal?
    let tipo: TipoOperacionBancaria?
    /// Referencia 2 y referencia 1, por si no hay registros 23.
    let referencias: [String]
    var textos: [String] = []

    func linea() -> LineaExtracto {
        let unido = textos.joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let concepto = unido.isEmpty
            ? referencias.map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? "Apunte"
            : unido
        return LineaExtracto(
            fecha: fecha, fechaValor: fechaValor, importe: importe, concepto: concepto, saldo: saldo, tipo: tipo)
    }
}

/// Un registro de 80 caracteres con acceso por posiciones, contadas desde 1 como en la norma.
private struct Registro {
    let caracteres: [Character]

    init(_ texto: String) {
        var caracteres = Array(texto)
        if caracteres.count < 80 {
            caracteres += Array(repeating: " ", count: 80 - caracteres.count)
        }
        self.caracteres = caracteres
    }

    func texto(_ desde: Int, _ hasta: Int) -> String {
        String(caracteres[(desde - 1)..<hasta])
    }

    /// Fecha AAMMDD a partir de la posición dada.
    func fecha(_ desde: Int) -> Date? {
        let cifras = texto(desde, desde + 5)
        guard cifras.allSatisfy({ $0.isASCII && $0.isNumber }), let numero = Int(cifras) else { return nil }
        return FechaBancaria.dia(2000 + numero / 10000, (numero / 100) % 100, numero % 100)
    }

    /// Importe de 14 cifras (12 enteras y 2 decimales) a partir de la posición dada. `nil` si
    /// no son cifras o si pasa de lo que la app admite (`Cotas`): el formato deja escribir
    /// hasta un billón, y eso solo puede ser un archivo estropeado.
    func importe(_ desde: Int) -> Decimal? {
        let cifras = texto(desde, desde + 13)
        guard cifras.allSatisfy({ $0.isASCII && $0.isNumber }),
              let valor = Decimal(string: "\(cifras.prefix(12)).\(cifras.suffix(2))", locale: Locale(identifier: "en_US_POSIX")),
              Cotas.admite(importe: valor)
        else { return nil }
        return valor
    }
}
