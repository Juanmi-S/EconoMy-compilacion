import Foundation

public enum GrupoCategoria: String, Codable, Sendable, CaseIterable {
    case necesidades, caprichos, ahorro, ingresos
}

public struct Categoria: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var nombre: String
    /// Nombre de un SF Symbol.
    public var icono: String
    /// Color en hexadecimal, "#4E8F64".
    public var color: String
    public var grupo: GrupoCategoria
    public var oculta: Bool
    public var orden: Int
    public var padreID: UUID?

    public init(
        id: UUID = UUID(),
        nombre: String,
        icono: String,
        color: String,
        grupo: GrupoCategoria,
        oculta: Bool = false,
        orden: Int = 0,
        padreID: UUID? = nil
    ) {
        self.id = id
        self.nombre = nombre
        self.icono = icono
        self.color = color
        self.grupo = grupo
        self.oculta = oculta
        self.orden = orden
        self.padreID = padreID
    }

    public var esIngreso: Bool { grupo == .ingresos }

    /// Categorías con las que arranca la app (PRD, CAT-3). Cada llamada genera ids nuevos.
    public static func iniciales() -> [Categoria] {
        let datos: [(String, String, String, GrupoCategoria)] = [
            ("Vivienda", "house.fill", "#8C7B6B", .necesidades),
            ("Suministros", "bolt.fill", "#A08530", .necesidades),
            ("Supermercado", "cart.fill", "#4E8F64", .necesidades),
            ("Restaurantes", "fork.knife", "#B8723F", .caprichos),
            ("Transporte", "car.fill", "#4F78A8", .necesidades),
            ("Salud", "cross.case.fill", "#B5524A", .necesidades),
            ("Ocio", "ticket.fill", "#8A64A8", .caprichos),
            ("Compras", "bag.fill", "#B5586E", .caprichos),
            ("Suscripciones", "repeat", "#5E5EA8", .caprichos),
            ("Viajes", "airplane", "#4F8FAF", .caprichos),
            ("Educación", "book.fill", "#3E8E88", .necesidades),
            ("Regalos", "gift.fill", "#B86E80", .caprichos),
            ("Comisiones", "building.columns.fill", "#7C7C80", .necesidades),
            ("Otros", "ellipsis.circle.fill", "#7C7C80", .caprichos),
            ("Nómina", "briefcase.fill", "#47909B", .ingresos),
            ("Intereses", "percent", "#4E8F64", .ingresos),
            ("Bizum recibido", "arrow.down.circle.fill", "#3E8E88", .ingresos),
            ("Otros ingresos", "plus.circle.fill", "#7C7C80", .ingresos),
        ]
        return datos.enumerated().map { indice, dato in
            Categoria(nombre: dato.0, icono: dato.1, color: dato.2, grupo: dato.3, orden: indice)
        }
    }
}
