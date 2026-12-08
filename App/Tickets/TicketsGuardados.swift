import EconoMyCore
import Foundation
import SwiftData

/// Guardar y borrar tickets en el almacén. La pantalla de importar enseña lo que va a pasar
/// con estas mismas funciones, para que lo que se ve sea lo que se guarda.
@MainActor
enum TicketsGuardados {

    /// El pago que ya estaba y al que se adjuntaría el ticket: mismo importe, un día de margen
    /// y sin otro ticket ya adjunto.
    static func emparejado(
        _ ticket: Ticket, movimientos: [MovimientoGuardado], tickets: [TicketGuardado]
    ) -> MovimientoGuardado? {
        let yaConTicket = Set(tickets.compactMap(\.movimientoID))
        // Primero por importe, que es barato: así no se copian miles de transacciones cada vez.
        let buscado = -ticket.total
        let libres = movimientos.filter { $0.importe == buscado && !yaConTicket.contains($0.id) }
        guard let pago = EmparejadorDeTickets.movimiento(para: ticket, en: libres.map(\.nucleo)) else { return nil }
        return libres.first { $0.id == pago.id }
    }

    /// Las transacciones de los días en torno a la fecha del ticket. El núcleo solo casa un
    /// ticket con un pago de su día o de un día de diferencia; se leen dos de más por cada lado
    /// y es `emparejado` el que decide. Sin fecha no casa con ninguno. La vista previa y el
    /// guardado piden los candidatos aquí, para que el pago que se enseña sea el que se adjunta.
    static func pagosCercanos(a ticket: Ticket, en contexto: ModelContext) -> [MovimientoGuardado] {
        guard let fecha = ticket.fecha else { return [] }
        let dia = Calendar.madrid.startOfDay(for: fecha)
        return contexto.leer(FetchDescriptor<MovimientoGuardado>(predicate: Consultas.alrededorDe(dia, dias: 2)))
    }

    /// `true` si ya hay guardado un ticket del mismo comercio, día y total.
    static func yaImportado(_ ticket: Ticket, en tickets: [TicketGuardado]) -> Bool {
        tickets.contains { guardado in
            Ticket(comercio: guardado.comercio, fecha: guardado.fecha, total: guardado.total, lineas: [])
                .esElMismo(que: ticket)
        }
    }

    /// La categoría de un gasto creado por un ticket: la de una regla del usuario y, si no
    /// hay, Supermercado para los supermercados conocidos.
    static func categoria(
        para comercio: String, reglas: [Regla], categorias: [CategoriaGuardada]
    ) -> (UUID, OrigenCategoria)? {
        if let regla = MotorDeReglas.regla(para: comercio, en: reglas) {
            return (regla.categoriaID, .regla)
        }
        // Por palabras enteras: «dia» no puede acertar dentro de «Media» ni de «diario».
        let palabras = Set(comercio.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        if ImportadorDeTickets.supermercados.contains(where: { palabras.contains($0) }),
           let supermercado = categorias.first(where: { $0.nombre == "Supermercado" }) {
            return (supermercado.id, .regla)
        }
        return nil
    }

    /// Guarda el ticket ya revisado (`ticket`, con lo que el usuario haya corregido) con el
    /// original y el texto de `leido`. Se adjunta al pago que coincide o, si no hay ninguno,
    /// crea el gasto. Devuelve la transacción a la que queda adjunto, o `nil` si no se ha
    /// podido guardar (lo dice la alerta de siempre y no queda nada a medias).
    @discardableResult
    static func guardar(_ ticket: Ticket, leido: TicketLeido, cuentaID: UUID?, en contexto: ModelContext) -> UUID? {
        let movimientos = pagosCercanos(a: ticket, en: contexto)
        let tickets = contexto.leer(FetchDescriptor<TicketGuardado>())
        let reglas = contexto.leer(FetchDescriptor<ReglaGuardada>()).map(\.nucleo)
        let categorias = contexto.leer(FetchDescriptor<CategoriaGuardada>())
        let sugerida = categoria(para: ticket.comercio, reglas: reglas, categorias: categorias)
        let movimientoID: UUID

        if let pago = emparejado(ticket, movimientos: movimientos, tickets: tickets) {
            if pago.cuentaID == nil { pago.cuentaID = cuentaID }
            if pago.comercio.isEmpty { pago.comercio = ticket.comercio }
            if pago.categoriaID == nil, let sugerida {
                pago.categoriaID = sugerida.0
                pago.origenCategoria = sugerida.1
            }
            movimientoID = pago.id
        } else {
            let nuevo = Movimiento(
                fecha: ticket.fecha ?? .now, importe: -ticket.total,
                conceptoOriginal: ticket.comercio, comercio: ticket.comercio,
                origen: .ticket, estado: .confirmado, cuentaID: cuentaID,
                categoriaID: sugerida?.0, origenCategoria: sugerida?.1)
            contexto.insert(MovimientoGuardado(nuevo))
            movimientoID = nuevo.id
        }

        contexto.insert(TicketGuardado(
            ticket, movimientoID: movimientoID, texto: leido.texto,
            archivo: leido.archivo, tipoArchivo: leido.tipoArchivo))
        return contexto.guardar() ? movimientoID : nil
    }

    /// Borra solo el ticket (sus productos y el original): la transacción se queda. Devuelve
    /// por qué no se ha podido, o `nil` si se ha borrado.
    @discardableResult
    static func borrar(_ id: UUID, en contexto: ModelContext) -> ImpedimentoDeBorrado? {
        Borrador.borrar(.ticket(id), en: contexto)
    }
}
