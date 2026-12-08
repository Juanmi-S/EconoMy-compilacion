import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// El pago al que se adjunta un ticket al guardarlo es el mismo que enseñó la vista previa:
/// las dos pantallas piden los candidatos a la misma función.
@MainActor
@Suite("Ticket: el pago que se enseña es el que se guarda")
struct PagoDelTicketTests {
    private func instante(_ dia: Int, hora: Int = 12) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: dia, hour: hora)) ?? .now
    }

    @Test("Con dos pagos del mismo importe, uno dentro de la ventana y otro fuera, se adjunta al de dentro")
    func elDeDentro() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let dentro = Movimiento(fecha: instante(11), importe: -20, comercio: "Bar Central")
        let fuera = Movimiento(fecha: instante(17), importe: -20, comercio: "Bar Central")
        contexto.insert(MovimientoGuardado(fuera))
        contexto.insert(MovimientoGuardado(dentro))
        try contexto.save()

        let ticket = Ticket(comercio: "Bar Central", fecha: instante(10), total: 20, lineas: [])
        let leido = TicketLeido(
            ticket: ticket, texto: "Bar Central", archivo: Data([1]), tipoArchivo: "jpg", metodo: .basico)

        // Lo que enseña la vista previa.
        let candidatos = TicketsGuardados.pagosCercanos(a: ticket, en: contexto)
        #expect(candidatos.map(\.id) == [dentro.id])
        let ensenado = TicketsGuardados.emparejado(ticket, movimientos: candidatos, tickets: [])
        #expect(ensenado?.id == dentro.id)

        // Lo que se guarda.
        let adjuntoA = TicketsGuardados.guardar(ticket, leido: leido, cuentaID: nil, en: contexto)
        #expect(adjuntoA == dentro.id)
        let todos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(todos.count == 2)
    }

    @Test("Un ticket sin fecha no tiene pagos candidatos")
    func sinFecha() {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        contexto.insert(MovimientoGuardado(Movimiento(fecha: instante(10), importe: -20, comercio: "Bar Central")))
        let ticket = Ticket(comercio: "Bar Central", fecha: nil, total: 20, lineas: [])
        #expect(TicketsGuardados.pagosCercanos(a: ticket, en: contexto).isEmpty)
    }
}
