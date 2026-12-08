import Foundation

/// Copia completa de los datos en un archivo JSON (PRD, SEG-2).
/// Los datos van también en la copia de seguridad de iCloud del iPhone; para quien no la
/// tiene, esta es la única protección frente a perderlo.
public struct CopiaDeSeguridad: Equatable, Sendable {
    /// Súbelo cuando cambie el formato de forma incompatible, y añade la conversión
    /// desde las versiones anteriores. Los campos nuevos opcionales no lo necesitan.
    public static let versionActual = 1

    public var versionFormato: Int
    public var fecha: Date
    public var cuentas: [Cuenta]
    public var categorias: [Categoria]
    public var movimientos: [Movimiento]
    /// Añadido en el hito 2. Las copias anteriores no lo tienen y se leen como vacío.
    public var reglas: [Regla]
    /// Añadido en el hito 3: los productos de cada ticket (sin el PDF o la foto original).
    public var tickets: [TicketAdjunto]
    /// Añadido en el hito 3: los límites mensuales por categoría.
    public var presupuestos: [Presupuesto]
    /// Añadidos en el hito 4: inversiones (activos, operaciones, precios y planes) y metas.
    public var activos: [Activo]
    public var operaciones: [Operacion]
    public var precios: [PrecioActivo]
    public var planes: [PlanDeInversion]
    public var metas: [Meta]
    /// Añadidos al congelar el esquema: las importaciones (para deshacerlas) y lo que el
    /// usuario ha decidido sobre sus pagos recurrentes.
    public var lotes: [LoteDeImportacion]
    public var ajustesRecurrentes: [AjusteRecurrente]
    /// Los ajustes de negocio que viven fuera de la base de datos. Las copias anteriores no lo
    /// tienen: se leen como `nil` y al restaurarlas no se toca ningún ajuste.
    public var ajustes: AjustesDeLaApp?

    public init(
        fecha: Date = Date(),
        cuentas: [Cuenta],
        categorias: [Categoria],
        movimientos: [Movimiento],
        reglas: [Regla] = [],
        tickets: [TicketAdjunto] = [],
        presupuestos: [Presupuesto] = [],
        activos: [Activo] = [],
        operaciones: [Operacion] = [],
        precios: [PrecioActivo] = [],
        planes: [PlanDeInversion] = [],
        metas: [Meta] = [],
        lotes: [LoteDeImportacion] = [],
        ajustesRecurrentes: [AjusteRecurrente] = [],
        ajustes: AjustesDeLaApp? = nil
    ) {
        self.ajustes = ajustes
        self.lotes = lotes
        self.ajustesRecurrentes = ajustesRecurrentes
        self.versionFormato = Self.versionActual
        self.fecha = fecha
        self.cuentas = cuentas
        self.categorias = categorias
        self.movimientos = movimientos
        self.reglas = reglas
        self.tickets = tickets
        self.presupuestos = presupuestos
        self.activos = activos
        self.operaciones = operaciones
        self.precios = precios
        self.planes = planes
        self.metas = metas
    }

    public func codificar() throws -> Data {
        let codificador = JSONEncoder()
        codificador.outputFormatting = [.prettyPrinted, .sortedKeys]
        codificador.dateEncodingStrategy = .iso8601
        return try codificador.encode(self)
    }

    public static func decodificar(_ datos: Data) throws -> CopiaDeSeguridad {
        let decodificador = JSONDecoder()
        decodificador.dateDecodingStrategy = .iso8601
        let copia = try decodificador.decode(CopiaDeSeguridad.self, from: datos)
        guard copia.versionFormato <= versionActual else {
            throw ErrorCopiaDeSeguridad.versionNoCompatible(copia.versionFormato)
        }
        return copia
    }
}

extension CopiaDeSeguridad: Codable {
    private enum CodingKeys: String, CodingKey {
        case versionFormato, fecha, cuentas, categorias, movimientos, reglas, tickets, presupuestos
        case activos, operaciones, precios, planes, metas, lotes, ajustesRecurrentes
        case ajustes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        versionFormato = try c.decode(Int.self, forKey: .versionFormato)
        fecha = try c.decode(Date.self, forKey: .fecha)
        cuentas = try c.decode([Cuenta].self, forKey: .cuentas)
        categorias = try c.decode([Categoria].self, forKey: .categorias)
        movimientos = try c.decode([Movimiento].self, forKey: .movimientos)
        reglas = try c.decodeIfPresent([Regla].self, forKey: .reglas) ?? []
        tickets = try c.decodeIfPresent([TicketAdjunto].self, forKey: .tickets) ?? []
        presupuestos = try c.decodeIfPresent([Presupuesto].self, forKey: .presupuestos) ?? []
        activos = try c.decodeIfPresent([Activo].self, forKey: .activos) ?? []
        operaciones = try c.decodeIfPresent([Operacion].self, forKey: .operaciones) ?? []
        precios = try c.decodeIfPresent([PrecioActivo].self, forKey: .precios) ?? []
        planes = try c.decodeIfPresent([PlanDeInversion].self, forKey: .planes) ?? []
        metas = try c.decodeIfPresent([Meta].self, forKey: .metas) ?? []
        lotes = try c.decodeIfPresent([LoteDeImportacion].self, forKey: .lotes) ?? []
        ajustesRecurrentes = try c.decodeIfPresent([AjusteRecurrente].self, forKey: .ajustesRecurrentes) ?? []
        ajustes = try c.decodeIfPresent(AjustesDeLaApp.self, forKey: .ajustes)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(versionFormato, forKey: .versionFormato)
        try c.encode(fecha, forKey: .fecha)
        try c.encode(cuentas, forKey: .cuentas)
        try c.encode(categorias, forKey: .categorias)
        try c.encode(movimientos, forKey: .movimientos)
        try c.encode(reglas, forKey: .reglas)
        try c.encode(tickets, forKey: .tickets)
        try c.encode(presupuestos, forKey: .presupuestos)
        try c.encode(activos, forKey: .activos)
        try c.encode(operaciones, forKey: .operaciones)
        try c.encode(precios, forKey: .precios)
        try c.encode(planes, forKey: .planes)
        try c.encode(metas, forKey: .metas)
        try c.encode(lotes, forKey: .lotes)
        try c.encode(ajustesRecurrentes, forKey: .ajustesRecurrentes)
        try c.encodeIfPresent(ajustes, forKey: .ajustes)
    }
}

public enum ErrorCopiaDeSeguridad: Error, Equatable {
    /// La copia es de una versión más nueva de la app.
    case versionNoCompatible(Int)
}
