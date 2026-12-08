import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Auditoría, I2: el Atajo de Apple Pay, con una automatización que a veces se dispara dos veces
/// por el mismo pago, no puede apuntarlo dos veces; y si el guardado falla no puede dejar el pago
/// pendiente en el contexto de la app, porque un reintento lo duplicaría.
@MainActor
@Suite("El Atajo de Apple Pay no duplica ni deja pagos a medias", .serialized)
struct RegistrarPagoSinDuplicadosTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12)) ?? .now
    private let fallo = NSError(domain: "PruebaDeRegistrarPago", code: 3)

    private func registrar(
        _ contexto: ModelContext, ahora: Date, importe: String = "3,50 €", comercio: String = "CAFE CENTRAL",
        tarjeta: String? = "Visa Azul", guardado: (ModelContext) throws -> Void = { try $0.save() }
    ) async throws -> String {
        try await RegistrarPagoIntent.registrar(
            importe: importe, comercio: comercio, tarjeta: tarjeta, contexto: contexto, ia: IAApagada(),
            registro: Diagnostico(archivo: nil), ahora: ahora, centro: CentroDePrueba(), guardado: guardado)
    }

    private func cuantos(_ contexto: ModelContext) throws -> Int {
        try contexto.fetchCount(FetchDescriptor<MovimientoGuardado>())
    }

    @Test("El mismo pago dos veces con unos segundos de diferencia se apunta una sola vez, y el Atajo avisa de que ya lo tenía")
    func dobleDisparo() async throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let primero = try await registrar(contexto, ahora: hoy)
        let segundo = try await registrar(contexto, ahora: hoy.addingTimeInterval(4))
        #expect(try cuantos(contexto) == 1)
        #expect(primero.hasPrefix("Apuntado: "))
        #expect(segundo.hasPrefix("Ya lo tenía apuntado: "))
        #expect(segundo == RegistrarPagoIntent.dialogoDeYaApuntado(primero))
        #expect(!contexto.hasChanges)
    }

    @Test("Dos pagos iguales con minutos de diferencia son dos pagos de verdad")
    func dosCafes() async throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        _ = try await registrar(contexto, ahora: hoy)
        _ = try await registrar(contexto, ahora: hoy.addingTimeInterval(5 * 60))
        #expect(try cuantos(contexto) == 2)
    }

    @Test("Con otro importe, otro comercio u otra tarjeta, aunque sea al momento, es otro pago")
    func distintos() async throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        _ = try await registrar(contexto, ahora: hoy)
        _ = try await registrar(contexto, ahora: hoy.addingTimeInterval(2), importe: "4,00 €")
        _ = try await registrar(contexto, ahora: hoy.addingTimeInterval(2), comercio: "BAR LA ESQUINA")
        _ = try await registrar(contexto, ahora: hoy.addingTimeInterval(2), tarjeta: "Visa Roja")
        #expect(try cuantos(contexto) == 4)
    }

    @Test("Si el guardado falla, el pago no se queda pendiente en el contexto y un reintento no lo duplica")
    func guardadoQueFalla() async throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let falloDePrueba = fallo
        var capturado: (any Error)?
        do {
            _ = try await registrar(contexto, ahora: hoy) { _ in throw falloDePrueba }
        } catch {
            capturado = error
        }
        #expect((capturado as NSError?)?.code == 3)
        #expect(!contexto.hasChanges)
        #expect(try cuantos(contexto) == 0)

        // El siguiente guardado de cualquier pantalla no escribe nada.
        try contexto.save()
        #expect(try cuantos(ModelContext(contexto.container)) == 0)

        // Y el reintento deja uno solo.
        _ = try await registrar(contexto, ahora: hoy.addingTimeInterval(3))
        #expect(try cuantos(contexto) == 1)
    }
}
