import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Paso 7.4: lo que VoiceOver lee. Los iconos que se eligen tienen nombre (antes leía el nombre
/// interno del símbolo, en inglés) y lo que aparece lejos del foco se dice en voz alta: la
/// respuesta de Emy y la barra de «Deshacer».
@MainActor
@Suite("VoiceOver")
struct VoiceOverTests {
    @Test("Cada icono que se puede elegir en una categoría tiene nombre, y no hay dos iguales")
    func iconosDeCategoria() {
        let nombres = Estilo.iconosCategoria.map { Estilo.nombreDeIcono($0) }
        #expect(!nombres.contains("Icono"))
        #expect(Set(nombres).count == Estilo.iconosCategoria.count)
        // El icono con el que nace una categoría nueva.
        #expect(Estilo.nombreDeIcono("tag.fill") == "Etiqueta")
    }

    @Test("Cada símbolo que se puede elegir en una meta tiene nombre, y no hay dos iguales")
    func simbolosDeMeta() {
        let nombres = FormularioMeta.iconos.map { Estilo.nombreDeIcono($0) }
        #expect(!nombres.contains("Icono"))
        #expect(Set(nombres).count == FormularioMeta.iconos.count)
    }

    @Test("Un símbolo que no está en la lista se lee como «Icono», no con su nombre interno")
    func iconoDesconocido() {
        #expect(Estilo.nombreDeIcono("questionmark.folder") == "Icono")
    }

    @Test("Cada color de la paleta de categorías tiene nombre")
    func colores() {
        let nombres = Estilo.coloresCategoria.map { Estilo.nombreDeColor($0) }
        #expect(!nombres.contains("Color"))
        #expect(Set(nombres).count == Estilo.coloresCategoria.count)
    }

    @Test("La respuesta de Emy se anuncia con quién habla y sin los asteriscos de las negritas")
    func respuestaDeEmy() {
        let respuesta = RespuestaEmy.sencilla(
            "En noviembre gastaste **312,40 €** en comida.",
            lineas: ["Super La Plaza: **180,00 €**"],
            consulta: Consulta(tipo: .gasto))
        let anuncio = VistaEmy.anuncio(de: respuesta)
        #expect(anuncio.hasPrefix("Emy: En noviembre gastaste 312,40 €"))
        #expect(anuncio.contains("Super La Plaza: 180,00 €"))
        #expect(!anuncio.contains("*"))
    }

    @Test("Lo anunciado queda apuntado")
    func loAnunciado() {
        Anuncios.decir(Deshacer.anuncioDeBorrado)
        #expect(Anuncios.ultimo == Deshacer.anuncioDeBorrado)
        #expect(Deshacer.anuncioDeBorrado.contains("Deshacer"))
    }

    @Test("«Deshacer» dura cinco segundos, y veinte con VoiceOver o Control por botón")
    func tiempoParaDeshacer() {
        #expect(Deshacer.segundos(conAyuda: false) == 5)
        #expect(Deshacer.segundos(conAyuda: true) == 20)
    }
}
