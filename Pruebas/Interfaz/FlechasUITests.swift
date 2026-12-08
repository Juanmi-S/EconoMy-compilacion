import XCTest

/// Paso 7.2: las flechas para pasar de mes y de periodo eran un dibujo de unos 12 pt de ancho,
/// difícil de acertar con el dedo. Ahora cada una responde en un área de al menos 44 × 44 pt.
final class FlechasUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testCadaFlechaMideAlMenos44Puntos() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        // Transacciones: el mes.
        app.buttons["Transacciones"].firstMatch.tap()
        medir(["Mes anterior", "Mes siguiente"], en: app, pantalla: "Transacciones")

        // Estadísticas: el periodo.
        app.buttons["Estadísticas"].firstMatch.tap()
        medir(["Periodo anterior", "Periodo siguiente"], en: app, pantalla: "Estadísticas")

        // Inicio → Presupuestos: el mes.
        app.buttons["Inicio"].firstMatch.tap()
        // «Ver el presupuesto» o «Ver los 3 presupuestos».
        let presupuestos = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Ver", "presupuesto")).firstMatch
        abrir(presupuestos, en: app, "Inicio no lleva a los presupuestos")
        medir(["Mes anterior", "Mes siguiente"], en: app, pantalla: "Presupuestos")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Inicio → la cuenta compartida, más abajo: el mes.
        abrir(queEmpiezaPor("Compartida", app.buttons), en: app, "Inicio no enseña la cuenta compartida")
        medir(["Mes anterior", "Mes siguiente"], en: app, pantalla: "la cuenta compartida")
    }

    // MARK: Ayudas

    /// Cada flecha existe y su área de toque mide al menos 44 × 44 pt.
    @MainActor
    private func medir(
        _ flechas: [String], en app: XCUIApplication, pantalla: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        for nombre in flechas {
            let flecha = app.buttons[nombre].firstMatch
            XCTAssertTrue(flecha.waitForExistence(timeout: 10), "En \(pantalla) no está «\(nombre)»", file: file, line: line)
            let medida = flecha.frame.size
            XCTAssertGreaterThanOrEqual(
                medida.width, 44, "«\(nombre)» de \(pantalla) mide \(medida.width) pt de ancho", file: file, line: line)
            XCTAssertGreaterThanOrEqual(
                medida.height, 44, "«\(nombre)» de \(pantalla) mide \(medida.height) pt de alto", file: file, line: line)
        }
    }

    /// Sube la pantalla hasta que el elemento se pueda tocar, y lo toca.
    @MainActor
    private func abrir(
        _ elemento: XCUIElement, en app: XCUIApplication, _ mensaje: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        _ = elemento.waitForExistence(timeout: 5)
        var intentos = 0
        while !(elemento.exists && elemento.isHittable) && intentos < 8 {
            app.swipeUp()
            intentos += 1
        }
        XCTAssertTrue(elemento.exists && elemento.isHittable, mensaje, file: file, line: line)
        elemento.tap()
    }

    @MainActor
    private func queEmpiezaPor(_ texto: String, _ consulta: XCUIElementQuery) -> XCUIElement {
        consulta.matching(NSPredicate(format: "label BEGINSWITH %@", texto)).firstMatch
    }
}
