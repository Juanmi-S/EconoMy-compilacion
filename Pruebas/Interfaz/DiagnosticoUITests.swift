import XCTest

/// Paso 4.8: la pantalla de Diagnóstico enseña los tiempos y los errores, evalúa la IA con los
/// 100 comercios inventados y deja exportar el registro.
final class DiagnosticoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testDiagnosticoEnsenaElRegistroYEvaluaLaIA() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        tocar(queEmpiezaPor("Ajustes", app.buttons), en: app, "No está el botón de Ajustes")
        tocar(queEmpiezaPor("Diagnóstico", app.buttons), en: app, "No está «Diagnóstico» en Ajustes")

        // La versión, los tres tiempos del TRD y el registro, vacío al empezar.
        XCTAssertTrue(conTexto("Sistema", en: app).waitForExistence(timeout: 10), "No se abre Diagnóstico")
        XCTAssertTrue(aparece("Arranque", en: app), "Falta el tiempo de arranque")
        XCTAssertTrue(aparece("Atajo de Apple Pay", en: app), "Falta el tiempo del Atajo")
        XCTAssertTrue(aparece("Sugerencia de categoría", en: app), "Falta el tiempo de la sugerencia")
        XCTAssertTrue(aparece("Ningún error registrado", en: app), "El registro no empieza sin errores")

        // La evaluación, con la IA de mentira de las pruebas: termina y dice cuántos acierta.
        tocar(app.buttons["Evaluar con 100 comercios inventados"].firstMatch, en: app, "No está el botón de evaluar")
        XCTAssertTrue(aparece("Aciertos", en: app), "La evaluación no termina")
        XCTAssertTrue(aparece("de 100 (", en: app), "La evaluación no ha pasado los 100 comercios")

        // El registro se puede exportar.
        XCTAssertTrue(aparece("Exportar el registro", en: app), "No está «Exportar el registro»")
        XCTAssertEqual(app.state, .runningForeground, "La app se ha cerrado en Diagnóstico")
    }

    // MARK: Ayudas

    /// Cualquier elemento cuya etiqueta contenga `texto`.
    @MainActor
    private func conTexto(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", texto)).firstMatch
    }

    /// Busca un elemento con ese texto, bajando por la pantalla poco a poco si hace falta: una
    /// lista solo tiene en pantalla las filas que se ven.
    @MainActor
    private func aparece(_ texto: String, en app: XCUIApplication) -> Bool {
        let elemento = conTexto(texto, en: app)
        for _ in 0..<6 {
            if elemento.waitForExistence(timeout: 4) { return true }
            app.swipeUp(velocity: .slow)
        }
        return elemento.exists
    }

    @MainActor
    private func queEmpiezaPor(_ texto: String, _ consulta: XCUIElementQuery) -> XCUIElement {
        consulta.matching(NSPredicate(format: "label BEGINSWITH %@", texto)).firstMatch
    }

    /// Sube la pantalla hasta que el elemento se pueda tocar.
    @MainActor
    private func desplazar(hasta elemento: XCUIElement, en app: XCUIApplication) {
        _ = elemento.waitForExistence(timeout: 5)
        var intentos = 0
        while !(elemento.exists && elemento.isHittable) && intentos < 8 {
            app.swipeUp()
            intentos += 1
        }
    }

    @MainActor
    private func tocar(
        _ elemento: XCUIElement, en app: XCUIApplication, _ mensaje: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        desplazar(hasta: elemento, en: app)
        XCTAssertTrue(elemento.exists, mensaje, file: file, line: line)
        elemento.tap()
    }
}
