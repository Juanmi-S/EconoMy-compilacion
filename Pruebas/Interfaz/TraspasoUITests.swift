import XCTest

/// Paso 6.1 (B8): apuntar a mano un traspaso entre dos cuentas tuyas, de principio a fin.
/// Antes el formulario solo ofrecía «Gasto» o «Ingreso».
final class TraspasoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testApuntarUnTraspasoEntreDosCuentas() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        // Transacciones → Añadir, que abre el formulario de un toque.
        tocar(app.buttons["Transacciones"].firstMatch, "No está la pestaña Transacciones")
        tocar(app.buttons["Añadir transacción"].firstMatch, "No está el botón de añadir")

        // El tercer segmento.
        XCTAssertTrue(app.buttons["Gasto"].firstMatch.waitForExistence(timeout: 10),
                      "No se abre el formulario. \(app.diagnostico())")
        XCTAssertFalse(queContiene("Traspaso a ", en: app).exists, "Ya había un traspaso apuntado a mano")
        tocar(app.buttons["Traspaso"].firstMatch, "El formulario no ofrece «Traspaso»")

        // De una cuenta a otra, y sin los campos de un gasto.
        XCTAssertTrue(queEmpiezaPor("De", en: app).waitForExistence(timeout: 10), "No se pregunta de qué cuenta sale")
        XCTAssertTrue(queEmpiezaPor("A,", en: app).exists || app.buttons["A"].exists || queEmpiezaPor("A ", en: app).exists,
                      "No se pregunta a qué cuenta llega")
        XCTAssertFalse(app.textFields["Comercio o concepto"].exists, "Un traspaso no tiene comercio")

        // Sin importe no se puede guardar.
        let guardar = app.buttons["Guardar"].firstMatch
        XCTAssertTrue(guardar.exists, "No está «Guardar»")
        XCTAssertFalse(guardar.isEnabled, "Se puede guardar un traspaso sin importe")

        let importe = app.textFields["importe"].firstMatch
        XCTAssertTrue(importe.waitForExistence(timeout: 10), "No está el campo del importe")
        importe.tap()
        importe.typeText("75")
        XCTAssertTrue(guardar.isEnabled, "Con importe y dos cuentas no deja guardar")
        guardar.tap()

        // De vuelta en la lista, con los dos lados del traspaso.
        let salida = queContiene("Traspaso a ", en: app)
        XCTAssertTrue(salida.waitForExistence(timeout: 15), "No aparece la salida del traspaso")
        XCTAssertTrue(queContiene("Traspaso desde ", en: app).waitForExistence(timeout: 10), "No aparece la entrada del traspaso")
        XCTAssertEqual(app.state, .runningForeground)

        // Al abrir cualquiera de los dos se edita el traspaso entero, no un gasto.
        salida.tap()
        XCTAssertTrue(app.navigationBars["Editar traspaso"].waitForExistence(timeout: 10), "Un lado del traspaso no abre el traspaso")
        XCTAssertTrue(app.buttons["Borrar traspaso"].firstMatch.exists || desplazarHasta(app.buttons["Borrar traspaso"].firstMatch, en: app),
                      "El traspaso no se puede borrar entero")
        XCTAssertFalse(app.buttons["Gasto"].exists, "Un traspaso ya apuntado no se convierte en gasto")
        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        XCTAssertTrue(salida.waitForExistence(timeout: 10), "Al cancelar, el traspaso ha desaparecido")
    }

    // MARK: Ayudas

    @MainActor
    private func queContiene(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", texto)).firstMatch
    }

    @MainActor
    private func queEmpiezaPor(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", texto)).firstMatch
    }

    @MainActor
    @discardableResult
    private func desplazarHasta(_ elemento: XCUIElement, en app: XCUIApplication) -> Bool {
        var intentos = 0
        while !(elemento.exists && elemento.isHittable) && intentos < 6 {
            app.swipeUp()
            intentos += 1
        }
        return elemento.exists
    }

    @MainActor
    private func tocar(_ elemento: XCUIElement, _ mensaje: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(elemento.waitForExistence(timeout: 10), mensaje, file: file, line: line)
        elemento.tap()
    }
}
