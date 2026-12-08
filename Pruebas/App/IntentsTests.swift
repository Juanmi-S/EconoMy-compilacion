import AppIntents
import Testing
@testable import EconoMy

/// Paso 5.4: lo que cada intent puede hacer con el iPhone bloqueado (PRD, ASI-3 y SEG-4).
/// Los que dicen cifras o apuntan con tus palabras piden Face ID; el del pago con Apple Pay
/// no, porque se lanza solo al pagar y únicamente apunta.
@Suite("Los intents y el iPhone bloqueado")
struct IntentsTests {

    @Test("«Apuntar» y «Preguntar a Emy» exigen identificarse con el iPhone bloqueado")
    func exigenIdentificarse() {
        #expect(ApuntarIntent.authenticationPolicy == .requiresAuthentication)
        #expect(PreguntarAEmyIntent.authenticationPolicy == .requiresAuthentication)
    }

    @Test("«Registrar pago» funciona con el iPhone bloqueado")
    func elPagoNo() {
        #expect(RegistrarPagoIntent.authenticationPolicy == .alwaysAllowed)
    }
}
