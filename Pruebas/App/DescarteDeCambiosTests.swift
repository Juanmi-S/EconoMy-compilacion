import Foundation
import Testing
@testable import EconoMy

/// Ficha E2: los formularios comparan lo que hay con lo que había al abrirse y, con algo
/// tocado, «Cancelar» pregunta antes de descartarlo.
@MainActor
@Suite("Descarte de cambios en los formularios")
struct DescarteDeCambiosTests {
    private struct Foto: Equatable {
        var nombre: String
        var importe: Int
    }

    @Test("Con la foto aún sin tomar no hay nada que perder")
    func sinFoto() {
        #expect(!DescarteDeCambios.hayCambios(inicial: Foto?.none, actual: Foto(nombre: "Viaje", importe: 3)))
    }

    @Test("Recién abierto, sin tocar nada, no hay cambios")
    func sinTocar() {
        let foto = Foto(nombre: "", importe: 0)
        #expect(!DescarteDeCambios.hayCambios(inicial: foto, actual: foto))
    }

    @Test("Escribir algo es un cambio, y dejarlo como estaba deja de serlo")
    func escribirYDeshacer() {
        let foto = Foto(nombre: "Viaje", importe: 100)
        #expect(DescarteDeCambios.hayCambios(inicial: foto, actual: Foto(nombre: "Viaje a Japón", importe: 100)))
        #expect(!DescarteDeCambios.hayCambios(inicial: foto, actual: Foto(nombre: "Viaje", importe: 100)))
    }

    @Test("«Cancelar» pregunta con cambios y cierra sin ellos")
    func accionAlCancelar() {
        #expect(DescarteDeCambios.accionAlCancelar(hayCambios: true) == .preguntar)
        #expect(DescarteDeCambios.accionAlCancelar(hayCambios: false) == .cerrar)
    }

    @Test("Las preguntas dicen qué se pierde, y la de editar es la de las transacciones")
    func preguntas() {
        #expect(DescarteDeCambios.preguntaAlDescartarNueva == "¿Descartar lo que has escrito?")
        #expect(DescarteDeCambios.preguntaAlDescartarCambios == "¿Descartar los cambios?")
        #expect(DescarteDeCambios.preguntaAlDescartarCambios == FormularioMovimiento.preguntaAlDescartarCambios)
    }
}
