import XCTest

/// Paso 6.13: ha llegado un pago con Apple Pay con una tarjeta que no es de ninguna cuenta.
/// Al abrirse, la app pregunta de qué cuenta es; al elegirla, no vuelve a preguntar.
final class TarjetaSinAsociarUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAlAbrirPideAsociarLaTarjeta() {
        let app = XCUIApplication.dePruebas()
        // Las pruebas no pueden pagar con Apple Pay: el pago llega por un argumento de arranque.
        app.launchArguments += ["-tarjetaDePrueba", "Tarjeta Rara"]
        app.launch()

        // La hoja sale sola al abrir, con el nombre de la tarjeta tal como lo mandó Cartera.
        let aviso = queContiene("con la tarjeta «Tarjeta Rara»", en: app)
        XCTAssertTrue(aviso.waitForExistence(timeout: 30), "Al abrir no se pide asociar la tarjeta")
        XCTAssertTrue(app.buttons["Ahora no"].firstMatch.exists, "No se puede dejar para luego")
        XCTAssertTrue(app.buttons["No preguntar por esta tarjeta"].firstMatch.exists, "No se puede decir que no pregunte más")

        // Se elige la cuenta.
        let cuenta = app.buttons["cuenta-para-tarjeta-Nómina"].firstMatch
        XCTAssertTrue(cuenta.waitForExistence(timeout: 10), "La hoja no ofrece la cuenta Nómina")
        cuenta.tap()

        // La hoja se cierra y no vuelve a salir: la tarjeta ya es de esa cuenta.
        XCTAssertTrue(aviso.waitForNonExistence(timeout: 10), "La hoja no se cierra al elegir la cuenta")
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 10), "No se vuelve a la app")
        XCTAssertFalse(aviso.waitForExistence(timeout: 3), "Se vuelve a preguntar por la misma tarjeta")
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    private func queContiene(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", texto)).firstMatch
    }
}
