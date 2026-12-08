import EconoMyCore
import Foundation
import SwiftData

@Model
final class PresupuestoGuardado {
    var id: UUID = UUID()
    var categoriaID: UUID = UUID()
    var limite: Decimal = 0
    var avisar: Bool = true

    init(_ presupuesto: Presupuesto) {
        id = presupuesto.id
        categoriaID = presupuesto.categoriaID
        limite = presupuesto.limite
        avisar = presupuesto.avisar
    }

    var nucleo: Presupuesto {
        Presupuesto(id: id, categoriaID: categoriaID, limite: limite, avisar: avisar)
    }
}
