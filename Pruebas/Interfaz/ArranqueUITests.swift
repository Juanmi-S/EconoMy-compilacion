import XCTest

/// Línea base del banco de pruebas de interfaz: la app arranca y el bloqueo responde.
final class ArranqueUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testArrancaYMuestraInicio() {
        let app = XCUIApplication.dePruebas()
        app.launch()

        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")
        XCTAssertFalse(app.staticTexts["EconoMy está bloqueada"].exists)
    }

    @MainActor
    func testSinConfigurarEmpiezaPorLaBienvenida() {
        let app = XCUIApplication.dePruebas(configurada: false)
        app.launch()

        XCTAssertTrue(app.buttons["Empezar"].firstMatch.waitForExistence(timeout: 30), "No aparece la bienvenida")
        // Tras reinstalar, se puede entrar con una copia en vez de empezar de cero.
        XCTAssertTrue(app.buttons["Restaurar una copia"].firstMatch.exists, "La bienvenida no deja restaurar una copia")
    }

    @MainActor
    func testElBloqueoSigueHastaQueTeIdentificas() {
        // El autenticador falso rechaza el primer intento (el del arranque) y acepta el segundo.
        let app = XCUIApplication.dePruebas(bloqueo: true, autenticacion: "no,si")
        app.launch()

        let aviso = app.staticTexts["EconoMy está bloqueada"]
        XCTAssertTrue(aviso.waitForExistence(timeout: 30), "La app no arranca bloqueada")

        app.buttons["Desbloquear con Face ID"].tap()
        XCTAssertTrue(aviso.waitForNonExistence(timeout: 10), "El bloqueo no se quita tras identificarse")
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 10))
    }
}
