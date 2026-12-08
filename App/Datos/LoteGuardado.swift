import EconoMyCore
import Foundation
import SwiftData

/// Una importación de un extracto (ver `LoteDeImportacion`). Las transacciones que creó
/// llevan su `id` en `MovimientoGuardado.loteID`.
@Model
final class LoteGuardado {
    var id: UUID = UUID()
    var fecha: Date = Date()
    var cuentaID: UUID? = nil
    var archivo: String = ""
    var creadas: Int = 0
    /// Las transacciones que ya existían y la importación cambió, como estaban antes, en
    /// JSON (los importes van como texto exacto).
    var anterioresJSON: Data = Data()

    init(_ lote: LoteDeImportacion) {
        id = lote.id
        fecha = lote.fecha
        cuentaID = lote.cuentaID
        archivo = lote.archivo
        creadas = lote.creadas
        anterioresJSON = (try? JSONEncoder().encode(lote.anteriores)) ?? Data()
    }

    var anteriores: [Movimiento] {
        (try? JSONDecoder().decode([Movimiento].self, from: anterioresJSON)) ?? []
    }

    var nucleo: LoteDeImportacion {
        LoteDeImportacion(
            id: id, fecha: fecha, cuentaID: cuentaID, archivo: archivo, creadas: creadas, anteriores: anteriores)
    }
}
