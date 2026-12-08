import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Paso 7.6: «Cancelar» y deslizar la hoja cerraban el formulario con lo escrito dentro, sin
/// preguntar. Ahora, si se ha tocado algo, se pregunta antes de perderlo.
@MainActor
@Suite("Aviso antes de perder lo escrito")
struct DescartarLoEscritoTests {
    private let ahora = Date(timeIntervalSince1970: 1_796_000_000)

    private func dePartida() -> ContenidoDelFormulario {
        ContenidoDelFormulario(fecha: ahora, cuentaID: UUID())
    }

    @Test("Recién abierto no hay nada que perder")
    func sinTocar() {
        let partida = dePartida()
        #expect(!partida.haCambiado(a: partida))
    }

    @Test("Unos espacios de más no son un cambio")
    func soloEspacios() {
        let partida = dePartida()
        var otro = partida
        otro.comercio = "  "
        otro.nota = "\n"
        #expect(!partida.haCambiado(a: otro))
    }

    @Test("Con el importe escrito, hay algo que perder")
    func conImporte() {
        let partida = dePartida()
        var otro = partida
        otro.importe = "12,34"
        #expect(partida.haCambiado(a: otro))
    }

    @Test("Cambiar el tipo, la fecha, la cuenta, la categoría o la nota cuenta como cambio")
    func cadaCampo() {
        let partida = dePartida()

        var tipo = partida
        tipo.tipo = .ingreso
        #expect(partida.haCambiado(a: tipo))

        var fecha = partida
        fecha.fecha = ahora.addingTimeInterval(-86_400)
        #expect(partida.haCambiado(a: fecha))

        var cuenta = partida
        cuenta.cuentaID = UUID()
        #expect(partida.haCambiado(a: cuenta))

        var categoria = partida
        categoria.categoriaID = UUID()
        #expect(partida.haCambiado(a: categoria))

        var nota = partida
        nota.nota = "Cena"
        #expect(partida.haCambiado(a: nota))

        var frase = partida
        frase.frase = "45 € cena con amigos ayer"
        #expect(partida.haCambiado(a: frase))

        var aportante = partida
        aportante.aportante = .pareja
        #expect(partida.haCambiado(a: aportante))
    }

    @Test("Al editar, dejarlo como estaba no es un cambio")
    func deVueltaAlPrincipio() {
        var partida = dePartida()
        partida.importe = "45,00"
        partida.comercio = "Super La Plaza"
        var otro = partida
        otro.importe = "46,00"
        #expect(partida.haCambiado(a: otro))
        otro.importe = "45,00"
        #expect(!partida.haCambiado(a: otro))
    }

    @Test("Las dos preguntas dicen qué se pierde")
    func preguntas() {
        #expect(FormularioMovimiento.preguntaAlDescartarNueva == "¿Descartar esta transacción?")
        #expect(FormularioMovimiento.preguntaAlDescartarCambios == "¿Descartar los cambios?")
    }
}
