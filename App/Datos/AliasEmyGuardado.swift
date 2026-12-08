import EconoMyCore
import Foundation
import SwiftData

/// Cómo llama el usuario a una categoría o un comercio: «el súper» → «Supermercado».
@Model
final class AliasEmyGuardado {
    var alias: String = ""
    var destino: String = ""
    var creado: Date = Date()

    init(alias: String, destino: String) {
        self.alias = alias
        self.destino = destino
    }
}
