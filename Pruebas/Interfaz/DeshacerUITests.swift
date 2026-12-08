import XCTest

/// Paso 7.7: descartar una transacción en Por revisar se puede deshacer, y «Confirmar todo»
/// pregunta antes. Antes las dos cosas se hacían con un gesto y sin vuelta atrás.
final class DeshacerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testDescartarYDeshacerRecuperaLaTransaccion() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        // Transacciones → Por revisar.
        tocar(app.buttons["Transacciones"].firstMatch, "No está la pestaña Transacciones")
        tocar(app.buttons["Por revisar"].firstMatch, "No está el botón de Por revisar")
        let fila = queContiene("Cafeteria Central", en: app)
        XCTAssertTrue(fila.waitForExistence(timeout: 10), "En Por revisar no está el pago de la cafetería")

        // Descartar: la fila se va y sale la barra con «Deshacer».
        fila.swipeLeft()
        let descartar = app.buttons["Descartar"].firstMatch
        if descartar.waitForExistence(timeout: 3) { descartar.tap() }
        XCTAssertTrue(app.staticTexts["Transacción descartada"].waitForExistence(timeout: 10), "No se ofrece deshacer")
        XCTAssertTrue(esperar(10) { !queContiene("Cafeteria Central", en: app).exists }, "La transacción no se ha descartado")

        // Deshacer: vuelve a la bandeja.
        tocar(app.buttons["Deshacer"].firstMatch, "No está «Deshacer»")
        XCTAssertTrue(queContiene("Cafeteria Central", en: app).waitForExistence(timeout: 10), "Deshacer no recupera la transacción")
        XCTAssertTrue(esperar(10) { !app.staticTexts["Transacción descartada"].exists }, "La barra sigue tras deshacer")

        // «Confirmar todo» pregunta antes de hacerlo.
        tocar(app.buttons["Confirmar todo"].firstMatch, "No está «Confirmar todo»")
        XCTAssertTrue(queEmpiezaPor("¿Confirmar las", en: app).waitForExistence(timeout: 10), "«Confirmar todo» no pregunta")
        // El botón de la pregunta se llama igual que el de la barra: se toca el que se pueda tocar y no esté en la barra.
        app.tocarElTocable("Confirmar todo", fueraDeBarras: true)

        // Confirmadas: la bandeja queda vacía.
        XCTAssertTrue(app.staticTexts["Todo revisado"].waitForExistence(timeout: 10), "Tras confirmar todo, la bandeja no queda vacía")
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: Ayudas

    @MainActor
    private func esperar(_ segundos: TimeInterval, _ condicion: () -> Bool) -> Bool {
        let limite = Date().addingTimeInterval(segundos)
        while Date() < limite {
            if condicion() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return condicion()
    }

    @MainActor
    private func queContiene(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", texto)).firstMatch
    }

    @MainActor
    private func queEmpiezaPor(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", texto)).firstMatch
    }

    @MainActor
    private func tocar(_ elemento: XCUIElement, _ mensaje: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(elemento.waitForExistence(timeout: 10), mensaje, file: file, line: line)
        elemento.tap()
    }
}
