import EconoMyCore
import SwiftData
import SwiftUI

enum EdicionMeta: Identifiable {
    case nueva
    case editar(MetaGuardada)

    var id: String {
        switch self {
        case .nueva: "nueva"
        case .editar(let meta): meta.id.uuidString
        }
    }

    var meta: MetaGuardada? {
        if case .editar(let meta) = self { return meta }
        return nil
    }
}
