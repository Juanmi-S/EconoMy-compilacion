import Foundation

/// Lo que el usuario ha decidido sobre un pago recurrente: descartar uno que la app detectó,
/// corregirle algo (el importe, la fecha, la categoría...) o añadir uno a mano. Lo que no se
/// toca queda en `nil` y vale lo detectado.
public struct AjusteRecurrente: Identifiable, Hashable, Sendable {
    public var id: UUID
    /// El `id` del pago recurrente detectado al que se aplica. Vacío si se añadió a mano.
    public var recurrente: String
    /// No es un pago recurrente: no vuelve a salir.
    public var descartado: Bool
    public var comercio: String?
    /// Con su signo: negativo si es un pago.
    public var importe: Decimal?
    public var periodicidad: Periodicidad?
    public var proximaFecha: Date?
    public var categoriaID: UUID?
    public var cuentaID: UUID?
    public var creadoEn: Date

    public init(
        id: UUID = UUID(), recurrente: String, descartado: Bool = false, comercio: String? = nil, importe: Decimal? = nil,
        periodicidad: Periodicidad? = nil, proximaFecha: Date? = nil, categoriaID: UUID? = nil, cuentaID: UUID? = nil,
        creadoEn: Date = Date()
    ) {
        self.id = id
        self.recurrente = recurrente
        self.descartado = descartado
        self.comercio = comercio
        self.importe = importe
        self.periodicidad = periodicidad
        self.proximaFecha = proximaFecha
        self.categoriaID = categoriaID
        self.cuentaID = cuentaID
        self.creadoEn = creadoEn
    }

    /// Añadido a mano: no corrige ninguno detectado.
    public var esManual: Bool { recurrente.isEmpty }

    /// Cambia algo de lo detectado, además de descartarlo o no.
    public var corrigeAlgo: Bool {
        comercio != nil || importe != nil || periodicidad != nil || proximaFecha != nil
            || categoriaID != nil || cuentaID != nil
    }
}

extension AjusteRecurrente: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, recurrente, descartado, comercio, importe, periodicidad, proximaFecha, categoriaID, cuentaID, creadoEn
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        recurrente = try c.decode(String.self, forKey: .recurrente)
        descartado = try c.decodeIfPresent(Bool.self, forKey: .descartado) ?? false
        comercio = try c.decodeIfPresent(String.self, forKey: .comercio)
        importe = c.contains(.importe) ? try c.decodificarImporte(clave: .importe) : nil
        periodicidad = try c.decodeIfPresent(Periodicidad.self, forKey: .periodicidad)
        proximaFecha = try c.decodeIfPresent(Date.self, forKey: .proximaFecha)
        categoriaID = try c.decodeIfPresent(UUID.self, forKey: .categoriaID)
        cuentaID = try c.decodeIfPresent(UUID.self, forKey: .cuentaID)
        creadoEn = try c.decode(Date.self, forKey: .creadoEn)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(recurrente, forKey: .recurrente)
        try c.encode(descartado, forKey: .descartado)
        try c.encodeIfPresent(comercio, forKey: .comercio)
        if let importe { try c.codificar(importe: importe, clave: .importe) }
        try c.encodeIfPresent(periodicidad, forKey: .periodicidad)
        try c.encodeIfPresent(proximaFecha, forKey: .proximaFecha)
        try c.encodeIfPresent(categoriaID, forKey: .categoriaID)
        try c.encodeIfPresent(cuentaID, forKey: .cuentaID)
        try c.encode(creadoEn, forKey: .creadoEn)
    }
}

/// Aplica a los pagos recurrentes detectados lo que el usuario ha decidido sobre ellos.
public enum AjustesRecurrentes {
    static let prefijoManual = "manual·"

    /// Los pagos recurrentes como los quiere el usuario: sin los que descartó, con lo que
    /// corrigió y con los que añadió a mano. Ordenados por la fecha del próximo cargo.
    public static func aplicar(
        _ ajustes: [AjusteRecurrente], a detectados: [Recurrente], hoy: Date, calendario: Calendar = .madrid
    ) -> [Recurrente] {
        guard !ajustes.isEmpty else { return detectados }
        // Si hubiera dos ajustes del mismo recurrente, manda el último.
        var porRecurrente: [String: AjusteRecurrente] = [:]
        for ajuste in ajustes.sorted(by: { $0.creadoEn < $1.creadoEn }) where !ajuste.esManual {
            porRecurrente[ajuste.recurrente] = ajuste
        }
        var resultado: [Recurrente] = []
        for detectado in detectados {
            guard let ajuste = porRecurrente[detectado.id] else {
                resultado.append(detectado)
                continue
            }
            if !ajuste.descartado {
                resultado.append(corregido(detectado, con: ajuste, hoy: hoy, calendario: calendario))
            }
        }
        for ajuste in ajustes where ajuste.esManual && !ajuste.descartado {
            if let manual = manual(ajuste, hoy: hoy, calendario: calendario) { resultado.append(manual) }
        }
        return resultado.sorted { ($0.proximaFecha, $0.clave, $0.id) < ($1.proximaFecha, $1.clave, $1.id) }
    }

    /// Los detectados que el usuario descartó, para poder recuperarlos, con su ajuste.
    public static func descartados(
        _ ajustes: [AjusteRecurrente], de detectados: [Recurrente]
    ) -> [(recurrente: Recurrente, ajuste: AjusteRecurrente)] {
        let porID = Dictionary(detectados.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
        return ajustes.filter { $0.descartado && !$0.esManual }.compactMap { ajuste in
            porID[ajuste.recurrente].map { ($0, ajuste) }
        }
    }

    /// El ajuste que deja un pago detectado como el usuario lo ha dejado en el formulario:
    /// solo guarda lo que cambia respecto a lo detectado, para que lo demás siga al día con
    /// las transacciones. `nil` si no cambia nada (no hace falta ajuste).
    public static func correccion(
        de detectado: Recurrente, id: UUID = UUID(), comercio: String, importe: Decimal, periodicidad: Periodicidad,
        proximaFecha: Date, categoriaID: UUID?, cuentaID: UUID?, ahora: Date, calendario: Calendar = .madrid
    ) -> AjusteRecurrente? {
        let nombre = comercio.trimmingCharacters(in: .whitespacesAndNewlines)
        let redondeado = Dinero.redondear(importe)
        var ajuste = AjusteRecurrente(id: id, recurrente: detectado.id, creadoEn: ahora)
        if !nombre.isEmpty, nombre != detectado.comercio { ajuste.comercio = nombre }
        // El importe detectado es una mediana y puede traer más de dos decimales: se compara
        // como se enseña, para que guardar sin tocar nada no cuente como una corrección.
        if redondeado != 0, redondeado != Dinero.redondear(detectado.importe) { ajuste.importe = redondeado }
        if periodicidad != detectado.periodicidad { ajuste.periodicidad = periodicidad }
        if !calendario.isDate(proximaFecha, inSameDayAs: detectado.proximaFecha) { ajuste.proximaFecha = Cotas.acotar(proximaFecha) }
        if let categoriaID, categoriaID != detectado.categoriaID { ajuste.categoriaID = categoriaID }
        if let cuentaID, cuentaID != detectado.cuentaID { ajuste.cuentaID = cuentaID }
        return ajuste.corrigeAlgo ? ajuste : nil
    }

    /// Un pago recurrente añadido a mano. `nil` si le falta el nombre o el importe.
    public static func nuevo(
        id: UUID = UUID(), comercio: String, importe: Decimal, periodicidad: Periodicidad, proximaFecha: Date,
        categoriaID: UUID?, cuentaID: UUID?, ahora: Date
    ) -> AjusteRecurrente? {
        let nombre = comercio.trimmingCharacters(in: .whitespacesAndNewlines)
        let redondeado = Dinero.redondear(importe)
        guard !nombre.isEmpty, redondeado != 0, abs(redondeado) <= Cotas.importeMaximo else { return nil }
        return AjusteRecurrente(
            id: id, recurrente: "", comercio: nombre, importe: redondeado, periodicidad: periodicidad,
            proximaFecha: Cotas.acotar(proximaFecha), categoriaID: categoriaID, cuentaID: cuentaID, creadoEn: ahora)
    }

    /// El identificador del ajuste con el que se añadió a mano un recurrente; `nil` si es detectado.
    public static func idDelManual(_ recurrente: Recurrente) -> UUID? {
        guard recurrente.esManual, recurrente.id.hasPrefix(prefijoManual) else { return nil }
        return UUID(uuidString: String(recurrente.id.dropFirst(prefijoManual.count)))
    }

    private static func corregido(
        _ detectado: Recurrente, con ajuste: AjusteRecurrente, hoy: Date, calendario: Calendar
    ) -> Recurrente {
        let periodicidad = ajuste.periodicidad ?? detectado.periodicidad
        let proxima: Date
        if let fecha = ajuste.proximaFecha {
            proxima = siguiente(desde: fecha, cada: periodicidad, hoy: hoy, calendario: calendario)
        } else if periodicidad != detectado.periodicidad {
            proxima = siguiente(desde: detectado.ultimaFecha, cada: periodicidad, hoy: hoy, calendario: calendario, alMenosUnaVez: true)
        } else {
            proxima = detectado.proximaFecha
        }
        return Recurrente(
            clave: detectado.clave, comercio: ajuste.comercio ?? detectado.comercio,
            importe: ajuste.importe ?? detectado.importe, periodicidad: periodicidad,
            ocurrencias: detectado.ocurrencias, ultimaFecha: detectado.ultimaFecha, proximaFecha: proxima,
            categoriaID: ajuste.categoriaID ?? detectado.categoriaID, cuentaID: ajuste.cuentaID ?? detectado.cuentaID,
            movimientos: detectado.movimientos, variante: detectado.variante, idFijo: detectado.id)
    }

    private static func manual(_ ajuste: AjusteRecurrente, hoy: Date, calendario: Calendar) -> Recurrente? {
        guard let comercio = ajuste.comercio, !comercio.isEmpty, let importe = ajuste.importe, importe != 0,
              let periodicidad = ajuste.periodicidad, let fecha = ajuste.proximaFecha
        else { return nil }
        return Recurrente(
            clave: Texto.plegado(comercio), comercio: comercio, importe: importe, periodicidad: periodicidad,
            ocurrencias: 0, ultimaFecha: ajuste.creadoEn,
            proximaFecha: siguiente(desde: fecha, cada: periodicidad, hoy: hoy, calendario: calendario),
            categoriaID: ajuste.categoriaID, cuentaID: ajuste.cuentaID, movimientos: [],
            variante: nil, idFijo: prefijoManual + ajuste.id.uuidString)
    }

    /// La fecha que dijo el usuario o, si ya pasó, la siguiente que toca según la periodicidad:
    /// una fecha pasada no sirve para avisar.
    static func siguiente(
        desde fecha: Date, cada periodicidad: Periodicidad, hoy: Date, calendario: Calendar, alMenosUnaVez: Bool = false
    ) -> Date {
        let inicioDeHoy = calendario.startOfDay(for: hoy)
        if !alMenosUnaVez, fecha >= inicioDeHoy { return fecha }
        for salto in 1...2_000 {
            let candidata: Date?
            if let meses = periodicidad.meses {
                // Siempre desde la fecha de partida: sumar mes a mes iría perdiendo el día 31.
                candidata = calendario.date(byAdding: .month, value: meses * salto, to: fecha)
            } else {
                candidata = calendario.date(byAdding: .day, value: 7 * salto, to: fecha)
            }
            guard let candidata else { break }
            if candidata >= inicioDeHoy { return candidata }
        }
        return fecha
    }
}
