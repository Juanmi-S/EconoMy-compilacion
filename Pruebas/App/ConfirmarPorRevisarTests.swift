import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// «Confirmar todo» confirma lo que estaba en pantalla al preguntar, y solo eso.
@MainActor
@Suite("Por revisar: confirmar todo")
struct ConfirmarPorRevisarTests {
    @Test("Lo que entró después de dibujar la pantalla sigue por revisar")
    func loNuevoSigue() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let primero = MovimientoGuardado(Movimiento(fecha: .now, importe: -9, comercio: "Bar Central", estado: .porRevisar))
        contexto.insert(primero)
        try contexto.save()
        // La pantalla se dibujó con una sola pendiente; después entra otra.
        let vistas: Set<UUID> = [primero.id]
        let segundo = MovimientoGuardado(Movimiento(fecha: .now, importe: -4, comercio: "Cafetería Norte", estado: .porRevisar))
        contexto.insert(segundo)
        try contexto.save()

        let guardado = VistaPorRevisar.confirmarLoQueHayPorRevisar(en: contexto, vistas: vistas)
        #expect(guardado)
        #expect(primero.estado == .confirmado)
        #expect(segundo.estado == .porRevisar)
    }

    @Test("Con tres por revisar y dos vistas, se confirman dos y la tercera sigue")
    func soloLasVistas() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let uno = MovimientoGuardado(Movimiento(fecha: .now, importe: -9, comercio: "Bar Central", estado: .porRevisar))
        let dos = MovimientoGuardado(Movimiento(fecha: .now, importe: -4, comercio: "Cafetería Norte", estado: .porRevisar))
        let tres = MovimientoGuardado(Movimiento(fecha: .now, importe: -7, comercio: "Kiosco Sur", estado: .porRevisar))
        for movimiento in [uno, dos, tres] { contexto.insert(movimiento) }
        try contexto.save()

        let guardado = VistaPorRevisar.confirmarLoQueHayPorRevisar(en: contexto, vistas: [uno.id, dos.id])
        #expect(guardado)
        #expect(uno.estado == .confirmado)
        #expect(dos.estado == .confirmado)
        #expect(tres.estado == .porRevisar)
    }

    @Test("Sin nada por revisar no hace nada")
    func sinNada() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let confirmada = MovimientoGuardado(Movimiento(fecha: .now, importe: -9, comercio: "Bar Central"))
        contexto.insert(confirmada)
        try contexto.save()
        #expect(!VistaPorRevisar.confirmarLoQueHayPorRevisar(en: contexto, vistas: [confirmada.id]))
    }
}
