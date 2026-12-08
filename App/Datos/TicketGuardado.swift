import EconoMyCore
import Foundation
import SwiftData

/// Un ticket importado: sus productos (en JSON, con los importes como texto exacto),
/// el texto leído y el archivo original (PDF o foto), fuera de la base de datos.
@Model
final class TicketGuardado {
    // El detalle de una transacción busca su ticket.
    #Index<TicketGuardado>([\.movimientoID])

    var id: UUID = UUID()
    var movimientoID: UUID? = nil
    var comercio: String = ""
    var fecha: Date? = nil
    var total: Decimal = 0
    var contenido: Data = Data()
    var textoOriginal: String = ""
    @Attribute(.externalStorage) var archivo: Data? = nil
    /// "pdf" o "jpg".
    var tipoArchivo: String = ""
    var creadoEn: Date = Date()

    init(_ ticket: Ticket, movimientoID: UUID?, texto: String = "", archivo: Data? = nil, tipoArchivo: String = "", id: UUID = UUID(),
         creadoEn: Date = Date()) {
        self.id = id
        self.movimientoID = movimientoID
        comercio = ticket.comercio
        fecha = ticket.fecha
        total = ticket.total
        contenido = (try? JSONEncoder().encode(ticket)) ?? Data()
        textoOriginal = texto
        self.archivo = archivo
        self.tipoArchivo = tipoArchivo
        self.creadoEn = creadoEn
    }

    var ticket: Ticket? {
        try? JSONDecoder().decode(Ticket.self, from: contenido)
    }

    var adjunto: TicketAdjunto? {
        ticket.map { TicketAdjunto(id: id, movimientoID: movimientoID, ticket: $0, creadoEn: creadoEn) }
    }

    /// Pone los datos de una copia de seguridad en un ticket que ya existía. Su archivo
    /// original y el texto leído se quedan como están: la copia no los lleva.
    func actualizar(con adjunto: TicketAdjunto) {
        movimientoID = adjunto.movimientoID
        comercio = adjunto.ticket.comercio
        fecha = adjunto.ticket.fecha
        total = adjunto.ticket.total
        contenido = (try? JSONEncoder().encode(adjunto.ticket)) ?? Data()
        creadoEn = adjunto.creadoEn
    }

    /// Vuelve a guardar un ticket que se había borrado, tal como estaba.
    convenience init(_ suelto: TicketSuelto) {
        self.init(
            Ticket(comercio: suelto.comercio, fecha: suelto.fecha, total: suelto.total, lineas: []),
            movimientoID: suelto.movimientoID, texto: suelto.textoOriginal, archivo: suelto.archivo,
            tipoArchivo: suelto.tipoArchivo, id: suelto.id, creadoEn: suelto.creadoEn)
        contenido = suelto.contenido
    }
}

/// Un ticket fuera del almacén, con todo lo suyo: lo que se guarda de un ticket recién borrado
/// mientras se puede deshacer.
struct TicketSuelto {
    let id: UUID
    let movimientoID: UUID?
    let comercio: String
    let fecha: Date?
    let total: Decimal
    let contenido: Data
    let textoOriginal: String
    let archivo: Data?
    let tipoArchivo: String
    let creadoEn: Date

    init(_ guardado: TicketGuardado) {
        id = guardado.id
        movimientoID = guardado.movimientoID
        comercio = guardado.comercio
        fecha = guardado.fecha
        total = guardado.total
        contenido = guardado.contenido
        textoOriginal = guardado.textoOriginal
        archivo = guardado.archivo
        tipoArchivo = guardado.tipoArchivo
        creadoEn = guardado.creadoEn
    }
}
