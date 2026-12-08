import Foundation

public enum TipoRegla: String, Codable, Sendable, CaseIterable {
    case contiene, empiezaPor, exacto
}

/// "Si el comercio contiene «mercadona», la categoría es Supermercado" (PRD, CAT-2).
public struct Regla: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var patron: String
    public var tipo: TipoRegla
    public var categoriaID: UUID
    public var prioridad: Int
    public var creadaEn: Date

    public init(
        id: UUID = UUID(), patron: String, tipo: TipoRegla = .contiene, categoriaID: UUID,
        prioridad: Int = 0, creadaEn: Date = Date()
    ) {
        self.id = id
        self.patron = patron
        self.tipo = tipo
        self.categoriaID = categoriaID
        self.prioridad = prioridad
        self.creadaEn = creadaEn
    }

    /// La regla que se crea cuando el usuario corrige la categoría de un comercio.
    public static func nueva(para comercio: String, categoriaID: UUID, fecha: Date = Date()) -> Regla {
        Regla(patron: NormalizadorDeComercios.limpiar(comercio), categoriaID: categoriaID, creadaEn: fecha)
    }
}

public enum MotorDeReglas {

    public static func coincide(_ regla: Regla, comercio: String) -> Bool {
        let clave = Texto.plegado(comercio)
        let patron = Texto.plegado(regla.patron)
        guard !clave.isEmpty, !patron.isEmpty else { return false }
        switch regla.tipo {
        case .contiene: return clave.contains(patron)
        case .empiezaPor: return clave.hasPrefix(patron)
        case .exacto: return clave == patron
        }
    }

    /// La regla que gana para un comercio: mayor prioridad; a igualdad, el patrón más largo
    /// (más específico); y a igualdad, la más reciente.
    public static func regla(para comercio: String, en reglas: [Regla]) -> Regla? {
        reglas
            .filter { coincide($0, comercio: comercio) }
            .max { a, b in
                (a.prioridad, Texto.plegado(a.patron).count, a.creadaEn)
                    < (b.prioridad, Texto.plegado(b.patron).count, b.creadaEn)
            }
    }
}

public enum AsignadorDeCuenta {

    /// La cuenta a la que pertenece una tarjeta, por el nombre que tiene en Cartera.
    /// Primero busca el nombre exacto y, si no, uno que contenga al otro.
    public static func cuenta(paraTarjeta tarjeta: String?, en cuentas: [Cuenta]) -> Cuenta? {
        guard let tarjeta else { return nil }
        let clave = Texto.plegado(tarjeta)
        guard !clave.isEmpty else { return nil }
        let activas = cuentas.filter { !$0.archivada }

        if let exacta = activas.first(where: { $0.tarjetas.contains { Texto.plegado($0.nombre) == clave } }) {
            return exacta
        }
        return activas.first { cuenta in
            cuenta.tarjetas.contains { tarjeta in
                let nombre = Texto.plegado(tarjeta.nombre)
                return !nombre.isEmpty && (clave.contains(nombre) || nombre.contains(clave))
            }
        }
    }

    /// La cuenta de un extracto, por el número con que la identifica el fichero ("3058 0001
    /// 1234567890" en la Norma 43: entidad, oficina y cuenta) frente al IBAN o al número que
    /// tiene apuntado cada cuenta. `nil` si ninguna lo tiene o si lo tienen varias.
    public static func cuenta(paraNumero numero: String?, en cuentas: [Cuenta]) -> Cuenta? {
        guard let numero else { return nil }
        let buscado = numeroReducido(numero)
        guard !buscado.isEmpty else { return nil }
        let suyas = cuentas.filter { !$0.archivada && numeroReducido($0.iban) == buscado }
        return suyas.count == 1 ? suyas.first : nil
    }

    /// Un número de cuenta reducido a lo que comparten todas sus formas: sin espacios ni
    /// guiones y, si es un IBAN español o un número de 20 cifras, sin el país ni los dígitos
    /// de control. Así "ES12 3058 0001 34 1234567890", "3058 0001 34 1234567890" y
    /// "3058 0001 1234567890" son la misma cuenta.
    public static func numeroReducido(_ numero: String) -> String {
        var limpio = numero.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        if limpio.count == 24, limpio.hasPrefix("ES"), limpio.dropFirst(2).allSatisfy(\.isNumber) {
            limpio = String(limpio.dropFirst(4))
        }
        if limpio.count == 20, limpio.allSatisfy(\.isNumber) {
            limpio = String(limpio.prefix(8)) + String(limpio.suffix(10))
        }
        return limpio
    }

    /// La cuenta de una tarjeta por sus 4 últimos dígitos (los que imprimen los tickets).
    public static func cuenta(paraUltimos4 ultimos4: String?, en cuentas: [Cuenta]) -> Cuenta? {
        guard let ultimos4, ultimos4.count == 4 else { return nil }
        return cuentas.first { cuenta in
            !cuenta.archivada && cuenta.tarjetas.contains { $0.ultimos4 == ultimos4 }
        }
    }
}

/// Resultado de procesar un pago que llega desde el Atajo de Apple Pay.
public struct PagoCapturado: Sendable {
    public let movimiento: Movimiento
    /// Hay un importe en euros apuntado. Es `false` si no se pudo leer o si venía en otra moneda.
    public let importeLeido: Bool
    public let cuentaEncontrada: Bool
    /// El importe venía en otra moneda: aquí va tal como llegó («$12.50»). No se apunta como
    /// euros; el movimiento queda a cero y por revisar.
    public let otraMoneda: String?
    /// Es dinero que vuelve (el importe llegó con signo): se apunta como entrada, no como gasto.
    public let esDevolucion: Bool
}

/// Convierte lo que manda la automatización «Transacción» de Atajos en un movimiento
/// «por revisar» (PRD, CAP-1). La categoría sale de las reglas; la IA se aplica después.
public enum CapturaApplePay {

    public static func procesar(
        importe texto: String,
        comercio: String,
        tarjeta: String?,
        fecha: Date,
        cuentas: [Cuenta],
        reglas: [Regla]
    ) -> PagoCapturado {
        let leido = LectorDeImportes.decimal(desde: texto)
        let moneda = leido == nil ? nil : otraMoneda(en: texto)
        let nombre = NormalizadorDeComercios.limpiar(comercio)
        let cuenta = AsignadorDeCuenta.cuenta(paraTarjeta: tarjeta, en: cuentas)
        let regla = MotorDeReglas.regla(para: nombre, en: reglas)

        // El pago normal llega sin signo y es un gasto. Con un menos o un más delante es dinero
        // que vuelve: una devolución.
        let devolucion = (leido ?? 0) < 0 || texto.trimmingCharacters(in: .whitespaces).hasPrefix("+")
        let importe: Decimal
        let nota: String
        if let leido, moneda == nil {
            let valor = Dinero.redondear(abs(leido))
            importe = devolucion ? valor : -valor
            nota = devolucion ? "Devolución." : ""
        } else if leido != nil {
            // Otra moneda: «$12.50» no son 12,50 €. Queda a cero hasta que el usuario ponga lo
            // que le cargue el banco.
            importe = 0
            nota = "Pago en otra moneda («\(texto.trimmingCharacters(in: .whitespaces))»). Pon el importe en euros que te cargue el banco."
        } else {
            importe = 0
            nota = "No se ha podido leer el importe «\(texto)»."
        }

        let movimiento = Movimiento(
            fecha: fecha,
            importe: importe,
            conceptoOriginal: comercio,
            comercio: nombre,
            nota: nota,
            origen: .applePay,
            estado: .porRevisar,
            cuentaID: cuenta?.id,
            categoriaID: regla?.categoriaID,
            origenCategoria: regla == nil ? nil : .regla,
            tarjeta: tarjeta.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 })
        return PagoCapturado(
            movimiento: movimiento, importeLeido: leido != nil && moneda == nil, cuentaEncontrada: cuenta != nil,
            otraMoneda: moneda, esDevolucion: devolucion && leido != nil)
    }

    /// Si el importe viene en una moneda que no es el euro, cómo la escribe («$», «US$», «GBP»).
    /// Sin símbolo ni código se entiende que son euros.
    static func otraMoneda(en texto: String) -> String? {
        if texto.contains("€") || Texto.plegado(texto).contains("eur") { return nil }
        // Lo que queda al quitar la cifra, su signo y los espacios.
        let resto = String(texto.filter { caracter in
            !caracter.isNumber && !caracter.isWhitespace && !",.-+()\u{2212}".contains(caracter)
        })
        guard !resto.isEmpty else { return nil }
        let conSimbolo = resto.unicodeScalars.contains { $0.properties.generalCategory == .currencySymbol }
        let esCodigo = (2...4).contains(resto.count) && resto.allSatisfy(\.isLetter)
        return conSimbolo || esCodigo ? resto : nil
    }
}
