import EconoMyCore
import Foundation
import SwiftData

@Model
final class CategoriaGuardada {
    var id: UUID = UUID()
    var nombre: String = ""
    var icono: String = "tag.fill"
    var color: String = "#8E8E93"
    var grupoRaw: String = GrupoCategoria.necesidades.rawValue
    var oculta: Bool = false
    var orden: Int = 0
    var padreID: UUID? = nil

    init(_ categoria: Categoria) {
        id = categoria.id
        nombre = categoria.nombre
        icono = categoria.icono
        color = categoria.color
        grupoRaw = categoria.grupo.rawValue
        oculta = categoria.oculta
        orden = categoria.orden
        padreID = categoria.padreID
    }

    var grupo: GrupoCategoria {
        get { GrupoCategoria(rawValue: grupoRaw) ?? .necesidades }
        set { grupoRaw = newValue.rawValue }
    }

    var esIngreso: Bool { grupo == .ingresos }

    var nucleo: Categoria {
        Categoria(
            id: id, nombre: nombre, icono: icono, color: color, grupo: grupo,
            oculta: oculta, orden: orden, padreID: padreID)
    }
}
