import EconoMyCore
import Foundation
import SwiftData

@Model
final class ReglaGuardada {
    var id: UUID = UUID()
    var patron: String = ""
    var tipoRaw: String = TipoRegla.contiene.rawValue
    var categoriaID: UUID = UUID()
    var prioridad: Int = 0
    var creadaEn: Date = Date()

    init(_ regla: Regla) {
        id = regla.id
        patron = regla.patron
        tipoRaw = regla.tipo.rawValue
        categoriaID = regla.categoriaID
        prioridad = regla.prioridad
        creadaEn = regla.creadaEn
    }

    var tipo: TipoRegla {
        get { TipoRegla(rawValue: tipoRaw) ?? .contiene }
        set { tipoRaw = newValue.rawValue }
    }

    var nucleo: Regla {
        Regla(id: id, patron: patron, tipo: tipo, categoriaID: categoriaID, prioridad: prioridad, creadaEn: creadaEn)
    }
}

// MARK: Hito 4: inversiones y metas
