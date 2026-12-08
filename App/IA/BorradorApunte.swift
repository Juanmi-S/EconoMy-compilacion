import EconoMyCore
import Foundation
import FoundationModels

struct BorradorApunte: Sendable, Equatable {
    var importe: Decimal?
    var esIngreso: Bool
    var fecha: Date
    var comercio: String
    var categoria: String?
    var cuenta: String?
}
