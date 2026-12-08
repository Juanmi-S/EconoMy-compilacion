import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Auditoría: un comercio con `*` o `_` en el nombre cambiaba el formato de la respuesta de
/// Emy, porque se pintaba como Markdown.
@Suite("Emy: el texto se pinta sin Markdown")
struct TextoDeEmyTests {

    @Test("Solo va en negrita lo que está entre marcas")
    func negrita() {
        let texto = Negritas.conFormato("Te quedan **25,00 €** de Ocio este mes.")
        let negritas = texto.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }
        #expect(negritas.count == 1)
        #expect(negritas.first.map { String(texto[$0.range].characters) } == "25,00 €")
        #expect(String(texto.characters) == "Te quedan 25,00 € de Ocio este mes.")
    }

    @Test("Los signos del nombre de un comercio se ven tal cual", arguments: [
        "PAYPAL *SPOTIFY", "APPLE_COM_BILL", "Bar *Pepe*", "_Cursiva_ SL", "[oferta](https://ejemplo.invalid)",
        "`codigo`", "~~tachado~~", "50% dto. %@ %lld", "<b>negrita</b>",
    ])
    func nombresRaros(_ comercio: String) {
        let texto = Negritas.conFormato("En noviembre gastaste **12,00 €** en \(comercio), en 1 pago.")
        #expect(String(texto.characters) == "En noviembre gastaste 12,00 € en \(comercio), en 1 pago.")
        let negritas = texto.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }
        #expect(negritas.map { String(texto[$0.range].characters) } == ["12,00 €"])
        // Nada se convierte en enlace ni en cursiva.
        #expect(texto.runs.allSatisfy { $0.link == nil })
        #expect(texto.runs.allSatisfy { $0.inlinePresentationIntent == nil || $0.inlinePresentationIntent == .stronglyEmphasized })
    }
}
