import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// B2-3: lo que devuelve el modelo no puede traer una fecha que la copia de seguridad rechazaría
/// al restaurar (fuera de 1990-2100). Ningún dato de estas pruebas es real.
@Suite("Fechas del modelo, acotadas")
struct FechasAcotadasTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12)) ?? .now

    private func apunte(fecha: String) -> ApunteGenerado {
        ApunteGenerado(importe: "12,50", esIngreso: false, fecha: fecha, comercio: "Café", categoria: "", cuenta: "")
    }

    private func ticket(fecha: String, hora: String = "") -> TicketGenerado {
        TicketGenerado(
            comercio: "Tienda de prueba", fecha: fecha, hora: hora, total: "10,00", tarjeta: "",
            productos: [ProductoGenerado(descripcion: "Pan", importe: "10,00")])
    }

    @Test("Un apunte con fecha fuera de los años admitidos cae a hoy", arguments: ["0001-01-01", "1985-06-01", "1989-12-31"])
    func apunteConFechaLejana(texto: String) {
        let borrador = Validador.borrador(apunte(fecha: texto), hoy: hoy, categorias: [], cuentas: [])
        #expect(borrador.fecha == hoy)
    }

    @Test("Un apunte con una fecha normal la conserva; uno en el futuro cae a hoy")
    func apunteConFechaNormal() throws {
        let borrador = Validador.borrador(apunte(fecha: "2026-12-01"), hoy: hoy, categorias: [], cuentas: [])
        let esperada = try #require(Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)))
        #expect(borrador.fecha == esperada)
        let futuro = Validador.borrador(apunte(fecha: "2027-03-01"), hoy: hoy, categorias: [], cuentas: [])
        #expect(futuro.fecha == hoy)
    }

    @Test("Un ticket con fecha fuera de los años admitidos queda sin fecha", arguments: ["0001-01-01", "1985-06-01", "2101-01-01"])
    func ticketConFechaLejana(texto: String) throws {
        let leido = try #require(Validador.ticket(ticket(fecha: texto, hora: "13:45")))
        #expect(leido.fecha == nil)
    }

    @Test("Un ticket con fecha normal la conserva, con su hora")
    func ticketConFechaNormal() throws {
        let leido = try #require(Validador.ticket(ticket(fecha: "2026-12-01", hora: "13:45")))
        let esperada = try #require(Calendar.madrid.date(from: DateComponents(
            year: 2026, month: 12, day: 1, hour: 13, minute: 45)))
        #expect(leido.fecha == esperada)
    }
}
