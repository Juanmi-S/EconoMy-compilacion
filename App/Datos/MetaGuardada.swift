import EconoMyCore
import Foundation
import SwiftData

@Model
final class MetaGuardada {
    var id: UUID = UUID()
    var nombre: String = ""
    var objetivo: Decimal = 0
    var fechaLimite: Date? = nil
    var cuentaID: UUID? = nil
    var icono: String = "target"

    init(_ meta: Meta) {
        id = meta.id
        nombre = meta.nombre
        objetivo = meta.objetivo
        fechaLimite = meta.fechaLimite
        cuentaID = meta.cuentaID
        icono = meta.icono
    }

    var nucleo: Meta {
        Meta(id: id, nombre: nombre, objetivo: objetivo, fechaLimite: fechaLimite, cuentaID: cuentaID, icono: icono)
    }
}

// MARK: Memoria de Emy (solo en el iPhone)
