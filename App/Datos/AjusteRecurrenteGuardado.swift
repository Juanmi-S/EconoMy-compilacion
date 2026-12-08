import EconoMyCore
import Foundation
import SwiftData

/// Lo que el usuario ha decidido sobre un pago recurrente (ver `AjusteRecurrente`):
/// descartarlo, corregirlo o añadir uno a mano.
@Model
final class AjusteRecurrenteGuardado {
    var id: UUID = UUID()
    /// El `id` del pago recurrente detectado. Vacío si se añadió a mano.
    var recurrente: String = ""
    var descartado: Bool = false
    var comercio: String? = nil
    var importe: Decimal? = nil
    var periodicidadRaw: String? = nil
    var proximaFecha: Date? = nil
    var categoriaID: UUID? = nil
    var cuentaID: UUID? = nil
    var creadoEn: Date = Date()

    init(_ ajuste: AjusteRecurrente) {
        id = ajuste.id
        recurrente = ajuste.recurrente
        descartado = ajuste.descartado
        comercio = ajuste.comercio
        importe = ajuste.importe
        periodicidadRaw = ajuste.periodicidad?.rawValue
        proximaFecha = ajuste.proximaFecha
        categoriaID = ajuste.categoriaID
        cuentaID = ajuste.cuentaID
        creadoEn = ajuste.creadoEn
    }

    var nucleo: AjusteRecurrente {
        AjusteRecurrente(
            id: id, recurrente: recurrente, descartado: descartado, comercio: comercio, importe: importe,
            periodicidad: periodicidadRaw.flatMap(Periodicidad.init(rawValue:)), proximaFecha: proximaFecha,
            categoriaID: categoriaID, cuentaID: cuentaID, creadoEn: creadoEn)
    }
}
