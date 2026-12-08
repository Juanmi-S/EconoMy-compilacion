import Foundation

public enum TipoCuenta: String, Codable, Sendable, CaseIterable {
    case corriente, remunerada, efectivo, inversion, prestamo
}

/// Una cuenta del usuario: corriente, remunerada, efectivo...
public struct Cuenta: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var nombre: String
    public var entidad: String
    public var tipo: TipoCuenta
    /// Saldo al final del día `fechaSaldoInicial`. En un préstamo es negativo.
    public var saldoInicial: Decimal
    public var fechaSaldoInicial: Date
    /// Tarjetas de la cuenta: por su nombre en Cartera se asignan los pagos con Apple Pay
    /// y por sus 4 últimos dígitos, los tickets.
    public var tarjetas: [Tarjeta]
    public var archivada: Bool
    /// Cuenta conjunta con la pareja: se ve aparte y no suma al patrimonio personal.
    public var compartida: Bool
    /// Parte propia fija (0,55 = 55 %). `nil`: se reparte cada mes según lo que aporta cada uno.
    public var porcentajePropio: Decimal?
    /// El IBAN o el número de cuenta, para repartir un extracto con varias cuentas. Vacío si
    /// no se ha puesto.
    public var iban: String
    /// Cómo se leen los extractos de esta cuenta cuando su formato no se reconoce solo: las
    /// columnas que el usuario asignó a mano la última vez.
    public var mapaDeColumnas: MapaDeColumnas?

    public init(
        id: UUID = UUID(),
        nombre: String,
        entidad: String = "",
        tipo: TipoCuenta = .corriente,
        saldoInicial: Decimal = 0,
        fechaSaldoInicial: Date,
        tarjetas: [Tarjeta] = [],
        archivada: Bool = false,
        compartida: Bool = false,
        porcentajePropio: Decimal? = nil,
        iban: String = "",
        mapaDeColumnas: MapaDeColumnas? = nil
    ) {
        self.iban = iban
        self.mapaDeColumnas = mapaDeColumnas
        self.id = id
        self.nombre = nombre
        self.entidad = entidad
        self.tipo = tipo
        self.saldoInicial = saldoInicial
        self.fechaSaldoInicial = fechaSaldoInicial
        self.tarjetas = tarjetas
        self.archivada = archivada
        self.compartida = compartida
        self.porcentajePropio = porcentajePropio
    }
}

extension Cuenta: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, nombre, entidad, tipo, saldoInicial, fechaSaldoInicial, tarjetas, archivada
        case compartida, porcentajePropio, iban, mapaDeColumnas
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        nombre = try c.decode(String.self, forKey: .nombre)
        entidad = try c.decode(String.self, forKey: .entidad)
        tipo = try c.decode(TipoCuenta.self, forKey: .tipo)
        saldoInicial = try c.decodificarImporte(clave: .saldoInicial)
        fechaSaldoInicial = try c.decode(Date.self, forKey: .fechaSaldoInicial)
        // Las primeras versiones guardaban solo nombres de tarjeta.
        if let antiguas = try? c.decode([String].self, forKey: .tarjetas) {
            tarjetas = antiguas.map { Tarjeta(nombre: $0) }
        } else {
            tarjetas = try c.decode([Tarjeta].self, forKey: .tarjetas)
        }
        archivada = try c.decode(Bool.self, forKey: .archivada)
        compartida = try c.decodeIfPresent(Bool.self, forKey: .compartida) ?? false
        porcentajePropio = c.contains(.porcentajePropio) ? try c.decodificarImporte(clave: .porcentajePropio) : nil
        iban = try c.decodeIfPresent(String.self, forKey: .iban) ?? ""
        mapaDeColumnas = try c.decodeIfPresent(MapaDeColumnas.self, forKey: .mapaDeColumnas)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(nombre, forKey: .nombre)
        try c.encode(entidad, forKey: .entidad)
        try c.encode(tipo, forKey: .tipo)
        try c.codificar(importe: saldoInicial, clave: .saldoInicial)
        try c.encode(fechaSaldoInicial, forKey: .fechaSaldoInicial)
        try c.encode(tarjetas, forKey: .tarjetas)
        try c.encode(archivada, forKey: .archivada)
        try c.encode(compartida, forKey: .compartida)
        if let porcentajePropio { try c.codificar(importe: porcentajePropio, clave: .porcentajePropio) }
        if !iban.isEmpty { try c.encode(iban, forKey: .iban) }
        try c.encodeIfPresent(mapaDeColumnas, forKey: .mapaDeColumnas)
    }
}
