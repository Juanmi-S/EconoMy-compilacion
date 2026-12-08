import Foundation
import Testing
import UserNotifications
@testable import EconoMy

/// Requisito: el recordatorio de la copia de seguridad es semanal. No basta un único aviso a los
/// siete días: tiene que repetirse cada semana mientras no haya una copia nueva.
@MainActor
@Suite("El recordatorio de la copia se repite cada semana", .serialized)
struct RecordatorioSemanalDeCopiaTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 10)) ?? .now

    @Test("El aviso de la copia se programa para repetirse cada semana")
    func avisoQueSeRepite() async throws {
        let ultima = hoy.addingTimeInterval(-3 * 24 * 3600)
        #expect(Recordatorios.avisoDeCopia(desde: ultima, ahora: hoy).repetirCadaSemana)

        let centro = CentroDePrueba()
        #expect(await Recordatorios.programarCopia(desde: ultima, ahora: hoy, centro: centro))
        #expect(try #require(centro.programados.first).repetirCadaSemana)
    }

    @Test("Para iOS, el aviso repetido es un disparador de calendario semanal: el día y la hora de la primera vez")
    func disparadorSemanal() throws {
        let aviso = Recordatorios.avisoDeCopia(desde: hoy.addingTimeInterval(-3 * 24 * 3600), ahora: hoy)
        let peticion = CentroDelSistema.peticion(aviso, ahora: hoy)
        let disparador = try #require(peticion.trigger as? UNCalendarNotificationTrigger)
        #expect(disparador.repeats)

        let primera = hoy.addingTimeInterval(try #require(aviso.espera))
        let esperados = Calendar.current.dateComponents([.weekday, .hour, .minute], from: primera)
        #expect(disparador.dateComponents.weekday == esperados.weekday)
        #expect(disparador.dateComponents.hour == esperados.hour)
        #expect(disparador.dateComponents.minute == esperados.minute)
        // Cada semana, no cada día: el día de la semana va fijado.
        #expect(disparador.dateComponents.weekday != nil)
    }

    @Test("Un aviso que no es semanal sigue saltando una sola vez")
    func avisoUnico() throws {
        let peticion = CentroDelSistema.peticion(Aviso(id: "otro", cuerpo: "Otro", espera: 3600), ahora: hoy)
        let disparador = try #require(peticion.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(!disparador.repeats)
    }

    @Test("Al hacer una copia nueva se reprograma desde su fecha, y solo queda un aviso")
    func alHacerUnaCopia() async throws {
        let centro = CentroDePrueba()
        _ = await Recordatorios.programarCopia(desde: hoy.addingTimeInterval(-20 * 24 * 3600), ahora: hoy, centro: centro)
        _ = await Recordatorios.programarCopia(desde: hoy, ahora: hoy, centro: centro)

        #expect(centro.programados.map(\.id) == [Recordatorios.idCopia])
        let espera: TimeInterval = try #require(centro.programados.first?.espera)
        let desvio: TimeInterval = abs(espera - 7 * 24 * 3600)
        #expect(desvio < 1)
    }
}
