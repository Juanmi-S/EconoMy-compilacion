import Foundation

// Modelo de las inversiones (PRD, INV-1 a INV-4): activos, operaciones, precios y planes
// periódicos. Los importes y las cantidades son Decimal y se guardan como texto exacto.

public enum TipoActivo: String, Codable, Sendable, CaseIterable {
    case etf, accion, fondo, cripto, bono
}

/// Un valor en el que se invierte: un ETF, una acción, un fondo...
public struct Activo: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var isin: String
    public var ticker: String
    public var nombre: String
    public var tipo: TipoActivo
    /// La cuenta del bróker donde está. Sus operaciones mueven el efectivo de esa cuenta.
    public var cuentaID: UUID?

    public init(
        id: UUID = UUID(), isin: String = "", ticker: String = "", nombre: String,
        tipo: TipoActivo, cuentaID: UUID? = nil
    ) {
        self.id = id
        self.isin = isin
        self.ticker = ticker
        self.nombre = nombre
        self.tipo = tipo
        self.cuentaID = cuentaID
    }
}

public enum TipoOperacion: String, Codable, Sendable, CaseIterable {
    case compra, venta, dividendo, comision
}

public enum EstadoOperacion: String, Codable, Sendable {
    /// Creada por un plan: falta confirmarla con la cantidad y el precio reales.
    case pendiente
    case confirmada
}

/// Una compra, una venta, un dividendo o una comisión de un activo.
public struct Operacion: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var activoID: UUID
    public var fecha: Date
    public var tipo: TipoOperacion
    /// Participaciones compradas o vendidas; en un dividendo, las que lo cobran. 0 en una comisión.
    public var cantidad: Decimal
    /// Precio por participación; en un dividendo, lo que se cobra por participación.
    public var precio: Decimal
    /// Comisiones; en un dividendo, la retención.
    public var gastos: Decimal
    public var estado: EstadoOperacion
    /// El plan que la creó, si la creó uno.
    public var planID: UUID?

    public init(
        id: UUID = UUID(), activoID: UUID, fecha: Date, tipo: TipoOperacion,
        cantidad: Decimal = 0, precio: Decimal = 0, gastos: Decimal = 0,
        estado: EstadoOperacion = .confirmada, planID: UUID? = nil
    ) {
        self.id = id
        self.activoID = activoID
        self.fecha = fecha
        self.tipo = tipo
        self.cantidad = cantidad
        self.precio = precio
        self.gastos = gastos
        self.estado = estado
        self.planID = planID
    }

    /// Cantidad × precio, en céntimos.
    public var bruto: Decimal { Dinero.redondear(cantidad * precio) }

    /// El dinero que entra (positivo) o sale (negativo) de la cuenta con esta operación.
    public var flujo: Decimal {
        switch tipo {
        case .compra: -(bruto + gastos)
        case .venta, .dividendo: bruto - gastos
        case .comision: -gastos
        }
    }
}

extension Operacion: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, activoID, fecha, tipo, cantidad, precio, gastos, estado, planID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        activoID = try c.decode(UUID.self, forKey: .activoID)
        fecha = try c.decode(Date.self, forKey: .fecha)
        tipo = try c.decode(TipoOperacion.self, forKey: .tipo)
        cantidad = try c.decodificarImporte(clave: .cantidad)
        precio = try c.decodificarImporte(clave: .precio)
        gastos = try c.decodificarImporte(clave: .gastos)
        estado = try c.decode(EstadoOperacion.self, forKey: .estado)
        planID = try c.decodeIfPresent(UUID.self, forKey: .planID)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(activoID, forKey: .activoID)
        try c.encode(fecha, forKey: .fecha)
        try c.encode(tipo, forKey: .tipo)
        try c.codificar(importe: cantidad, clave: .cantidad)
        try c.codificar(importe: precio, clave: .precio)
        try c.codificar(importe: gastos, clave: .gastos)
        try c.encode(estado, forKey: .estado)
        try c.encodeIfPresent(planID, forKey: .planID)
    }
}

/// El precio de un activo en una fecha. El más reciente valora la posición (INV-4).
public struct PrecioActivo: Hashable, Sendable {
    public var activoID: UUID
    public var fecha: Date
    public var valor: Decimal

    public init(activoID: UUID, fecha: Date, valor: Decimal) {
        self.activoID = activoID
        self.fecha = fecha
        self.valor = valor
    }
}

extension PrecioActivo: Codable {
    private enum CodingKeys: String, CodingKey {
        case activoID, fecha, valor
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        activoID = try c.decode(UUID.self, forKey: .activoID)
        fecha = try c.decode(Date.self, forKey: .fecha)
        valor = try c.decodificarImporte(clave: .valor)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(activoID, forKey: .activoID)
        try c.encode(fecha, forKey: .fecha)
        try c.codificar(importe: valor, clave: .valor)
    }
}

public enum PeriodicidadPlan: String, Codable, Sendable, CaseIterable {
    case semanal, quincenal, mensual, trimestral
}

/// Un plan de inversión periódico (INV-2): compra el mismo importe en cada fecha.
public struct PlanDeInversion: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var activoID: UUID
    public var importe: Decimal
    public var periodicidad: PeriodicidadPlan
    /// Día del mes (1–28) en los planes mensuales y trimestrales. Los semanales y quincenales
    /// cuentan desde `inicio`.
    public var dia: Int
    /// La primera aportación es la primera fecha del plan a partir de este día.
    public var inicio: Date
    public var activo: Bool
    /// Las aportaciones hasta este día (incluido) ya se crearon, aunque luego se borraran.
    public var generadoHasta: Date?

    public init(
        id: UUID = UUID(), activoID: UUID, importe: Decimal, periodicidad: PeriodicidadPlan = .mensual,
        dia: Int = 1, inicio: Date, activo: Bool = true, generadoHasta: Date? = nil
    ) {
        self.id = id
        self.activoID = activoID
        self.importe = importe
        self.periodicidad = periodicidad
        self.dia = dia
        self.inicio = inicio
        self.activo = activo
        self.generadoHasta = generadoHasta
    }
}

extension PlanDeInversion: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, activoID, importe, periodicidad, dia, inicio, activo, generadoHasta
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        activoID = try c.decode(UUID.self, forKey: .activoID)
        importe = try c.decodificarImporte(clave: .importe)
        periodicidad = try c.decode(PeriodicidadPlan.self, forKey: .periodicidad)
        dia = try c.decode(Int.self, forKey: .dia)
        inicio = try c.decode(Date.self, forKey: .inicio)
        activo = try c.decode(Bool.self, forKey: .activo)
        generadoHasta = try c.decodeIfPresent(Date.self, forKey: .generadoHasta)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(activoID, forKey: .activoID)
        try c.codificar(importe: importe, clave: .importe)
        try c.encode(periodicidad, forKey: .periodicidad)
        try c.encode(dia, forKey: .dia)
        try c.encode(inicio, forKey: .inicio)
        try c.encode(activo, forKey: .activo)
        try c.encodeIfPresent(generadoHasta, forKey: .generadoHasta)
    }
}

/// Todo lo de inversiones junto, para pasarlo a los cálculos.
public struct DatosCartera: Equatable, Sendable {
    public var activos: [Activo]
    public var operaciones: [Operacion]
    public var precios: [PrecioActivo]

    public init(activos: [Activo] = [], operaciones: [Operacion] = [], precios: [PrecioActivo] = []) {
        self.activos = activos
        self.operaciones = operaciones
        self.precios = precios
    }

    public static let vacia = DatosCartera()
}
