import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 7.8: los avisos se ven juntos en Ajustes → Avisos, y la ficha de un activo enseña sus
/// cinco últimas operaciones con un enlace a todas.
@MainActor
@Suite("Avisos en Ajustes y ficha de activo")
struct AjustesDeAvisosTests {
    private func presupuesto(avisar: Bool) throws -> (PresupuestoGuardado, ModelContext) {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let guardado = PresupuestoGuardado(Presupuesto(categoriaID: UUID(), limite: 200, avisar: avisar))
        contexto.insert(guardado)
        try contexto.save()
        return (guardado, contexto)
    }

    @Test("Encender el aviso de un presupuesto con permiso lo deja encendido y guardado")
    func conPermiso() async throws {
        let (guardado, contexto) = try presupuesto(avisar: false)
        let quedaEncendido = await AjustesDeAvisos.avisar(true, de: guardado, en: contexto, centro: CentroDePrueba())
        #expect(quedaEncendido)
        #expect(guardado.avisar)
        #expect(!contexto.hasChanges)
    }

    @Test("Si iOS no deja avisar, el aviso del presupuesto no se queda encendido en falso")
    func sinPermiso() async throws {
        let (guardado, contexto) = try presupuesto(avisar: false)
        let centro = CentroDePrueba(permiso: .denegado, concedeAlPreguntar: false)
        let quedaEncendido = await AjustesDeAvisos.avisar(true, de: guardado, en: contexto, centro: centro)
        #expect(!quedaEncendido)
        #expect(!guardado.avisar)
        #expect(!contexto.hasChanges)
    }

    @Test("Apagar el aviso no pregunta nada a iOS")
    func apagar() async throws {
        let (guardado, contexto) = try presupuesto(avisar: true)
        let centro = CentroDePrueba(permiso: .denegado, concedeAlPreguntar: false)
        let hecho = await AjustesDeAvisos.avisar(false, de: guardado, en: contexto, centro: centro)
        #expect(hecho)
        #expect(!guardado.avisar)
    }

    @Test("La ficha de un activo enseña cinco operaciones y enlaza a todas solo si hay más")
    func cincoYVerTodas() {
        #expect(VistaOperaciones.aLaVista == 5)
        #expect(VistaOperaciones.enlace(0) == nil)
        #expect(VistaOperaciones.enlace(5) == nil)
        #expect(VistaOperaciones.enlace(6) == "Ver las 6 operaciones")
        #expect(VistaOperaciones.enlace(23) == "Ver las 23 operaciones")
    }
}
