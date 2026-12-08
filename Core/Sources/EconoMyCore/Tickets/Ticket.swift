import Foundation

/// Tipo de producto de una línea de ticket, para saber en qué se va la compra.
public enum TipoDeProducto: String, Codable, Sendable, CaseIterable {
    case alimentacion, bebidas, limpiezaYHogar, higieneYBelleza, bebe, mascotas, otros
}

public enum Unidad: String, Codable, Sendable {
    case unidades, kilos
}

/// Un producto del ticket. `importe` ya incluye los descuentos de la propia línea (3x2...).
public struct LineaTicket: Equatable, Sendable {
    public var descripcion: String
    public var cantidad: Decimal
    public var unidad: Unidad
    public var precioUnitario: Decimal?
    public var importe: Decimal
    public var tipo: TipoDeProducto

    public init(
        descripcion: String, cantidad: Decimal = 1, unidad: Unidad = .unidades,
        precioUnitario: Decimal? = nil, importe: Decimal, tipo: TipoDeProducto? = nil
    ) {
        self.descripcion = descripcion
        self.cantidad = cantidad
        self.unidad = unidad
        self.precioUnitario = precioUnitario
        self.importe = importe
        self.tipo = tipo ?? ClasificadorDeProductos.tipo(de: descripcion)
    }
}

/// Un ticket de compra leído de un PDF o de una foto.
public struct Ticket: Equatable, Sendable {
    public var comercio: String
    public var fecha: Date?
    public var total: Decimal
    public var lineas: [LineaTicket]
    /// Cupones y descuentos que no son de un producto concreto (negativo o cero).
    public var descuentosGlobales: Decimal
    public var ultimos4Tarjeta: String?
    public var pagoEnEfectivo: Bool

    public init(
        comercio: String, fecha: Date?, total: Decimal, lineas: [LineaTicket],
        descuentosGlobales: Decimal = 0, ultimos4Tarjeta: String? = nil, pagoEnEfectivo: Bool = false
    ) {
        self.comercio = comercio
        self.fecha = fecha
        self.total = total
        self.lineas = lineas
        self.descuentosGlobales = descuentosGlobales
        self.ultimos4Tarjeta = ultimos4Tarjeta
        self.pagoEnEfectivo = pagoEnEfectivo
    }

    public var sumaLineas: Decimal {
        lineas.reduce(Decimal(0)) { $0 + $1.importe }
    }

    /// `true` si los productos y los descuentos suman exactamente el total (con margen de 1 céntimo).
    /// Si no cuadra, el ticket se ha leído mal y hay que revisarlo.
    public var cuadra: Bool {
        let diferencia = sumaLineas + descuentosGlobales - total
        return abs(diferencia) <= Decimal(1) / 100
    }
}

// MARK: - Codable (importes como texto exacto, como en el resto de la app)

extension LineaTicket: Codable {
    private enum CodingKeys: String, CodingKey {
        case descripcion, cantidad, unidad, precioUnitario, importe, tipo
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        descripcion = try c.decode(String.self, forKey: .descripcion)
        cantidad = try c.decodificarImporte(clave: .cantidad)
        unidad = try c.decode(Unidad.self, forKey: .unidad)
        precioUnitario = c.contains(.precioUnitario) ? try c.decodificarImporte(clave: .precioUnitario) : nil
        importe = try c.decodificarImporte(clave: .importe)
        tipo = try c.decode(TipoDeProducto.self, forKey: .tipo)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(descripcion, forKey: .descripcion)
        try c.codificar(importe: cantidad, clave: .cantidad)
        try c.encode(unidad, forKey: .unidad)
        if let precioUnitario { try c.codificar(importe: precioUnitario, clave: .precioUnitario) }
        try c.codificar(importe: importe, clave: .importe)
        try c.encode(tipo, forKey: .tipo)
    }
}

extension Ticket: Codable {
    private enum CodingKeys: String, CodingKey {
        case comercio, fecha, total, lineas, descuentosGlobales, ultimos4Tarjeta, pagoEnEfectivo
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        comercio = try c.decode(String.self, forKey: .comercio)
        fecha = try c.decodeIfPresent(Date.self, forKey: .fecha)
        total = try c.decodificarImporte(clave: .total)
        lineas = try c.decode([LineaTicket].self, forKey: .lineas)
        descuentosGlobales = try c.decodificarImporte(clave: .descuentosGlobales)
        ultimos4Tarjeta = try c.decodeIfPresent(String.self, forKey: .ultimos4Tarjeta)
        pagoEnEfectivo = try c.decode(Bool.self, forKey: .pagoEnEfectivo)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(comercio, forKey: .comercio)
        try c.encodeIfPresent(fecha, forKey: .fecha)
        try c.codificar(importe: total, clave: .total)
        try c.encode(lineas, forKey: .lineas)
        try c.codificar(importe: descuentosGlobales, clave: .descuentosGlobales)
        try c.encodeIfPresent(ultimos4Tarjeta, forKey: .ultimos4Tarjeta)
        try c.encode(pagoEnEfectivo, forKey: .pagoEnEfectivo)
    }
}
