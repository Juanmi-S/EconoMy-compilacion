import EconoMyCore
import SwiftData
import SwiftUI

enum EdicionPresupuesto: Identifiable {
    case nuevo
    case editar(PresupuestoGuardado)

    var id: String {
        switch self {
        case .nuevo: "nuevo"
        case .editar(let presupuesto): presupuesto.id.uuidString
        }
    }

    var presupuesto: PresupuestoGuardado? {
        if case .editar(let presupuesto) = self { return presupuesto }
        return nil
    }
}
