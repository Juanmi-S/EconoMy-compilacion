import XCTest

/// Ficha E2: ningún formulario pierde lo escrito sin preguntar. Con algo escrito, «Cancelar»
/// pregunta antes de descartarlo; sin tocar nada, cierra sin preguntar.
final class DescartarCambiosUITests: XCTestCase {
    private let pregunta = "¿Descartar lo que has escrito?"

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Cuenta nueva

    @MainActor
    func testCancelarUnaCuentaConAlgoEscritoPreguntaYConservaLoEscrito() {
        let app = abrirAjustes()
        abrirCuentaNueva(en: app)
        let campo = app.textFields["Nombre"].firstMatch
        campo.tap()
        campo.typeText("Cuenta de prueba")

        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        XCTAssertTrue(app.staticTexts[pregunta].waitForExistence(timeout: 10),
                      "«Cancelar» no pregunta con algo escrito. \(app.diagnostico())")

        // Tocar fuera de la pregunta (en iOS 26 es un globo sin «Seguir editando») deja el formulario como estaba.
        seguirEditando(en: app)
        XCTAssertTrue(campo.waitForExistence(timeout: 10), "El formulario se ha cerrado al seguir editando")
        XCTAssertEqual(campo.value as? String, "Cuenta de prueba", "Se ha perdido lo escrito")

        // «Descartar» lo cierra.
        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        XCTAssertTrue(app.staticTexts[pregunta].waitForExistence(timeout: 10), "«Cancelar» no vuelve a preguntar")
        tocar(app.buttons["Descartar"].firstMatch, "No está «Descartar»")
        XCTAssertTrue(campo.waitForNonExistence(timeout: 10), "El formulario sigue abierto tras descartar")
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testCancelarUnaCuentaSinTocarNadaCierraSinPreguntar() {
        let app = abrirAjustes()
        abrirCuentaNueva(en: app)
        let campo = app.textFields["Nombre"].firstMatch

        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        XCTAssertTrue(campo.waitForNonExistence(timeout: 10), "El formulario no se cierra sin cambios")
        XCTAssertFalse(app.staticTexts[pregunta].exists, "Pregunta aunque no se ha escrito nada")
    }

    // MARK: Categoría nueva

    @MainActor
    func testCancelarUnaCategoriaConAlgoEscritoPreguntaYDescartaLaCierra() {
        let app = abrirAjustes()
        abrirCategoriaNueva(en: app)
        let campo = app.textFields["Nombre"].firstMatch
        campo.tap()
        campo.typeText("Mascotas")

        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        XCTAssertTrue(app.staticTexts[pregunta].waitForExistence(timeout: 10),
                      "«Cancelar» no pregunta con algo escrito. \(app.diagnostico())")
        seguirEditando(en: app)
        XCTAssertEqual(campo.value as? String, "Mascotas", "Se ha perdido lo escrito")

        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        XCTAssertTrue(app.staticTexts[pregunta].waitForExistence(timeout: 10), "«Cancelar» no vuelve a preguntar")
        tocar(app.buttons["Descartar"].firstMatch, "No está «Descartar»")
        XCTAssertTrue(campo.waitForNonExistence(timeout: 10), "El formulario sigue abierto tras descartar")
    }

    @MainActor
    func testCancelarUnaCategoriaSinTocarNadaCierraSinPreguntar() {
        let app = abrirAjustes()
        abrirCategoriaNueva(en: app)
        let campo = app.textFields["Nombre"].firstMatch

        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        XCTAssertTrue(campo.waitForNonExistence(timeout: 10), "El formulario no se cierra sin cambios")
        XCTAssertFalse(app.staticTexts[pregunta].exists, "Pregunta aunque no se ha escrito nada")
    }

    // MARK: Pasos

    /// Cierra la pregunta tocando fuera del globo, sin descartar nada.
    @MainActor
    private func seguirEditando(en app: XCUIApplication) {
        let descartar = app.buttons["Descartar"].firstMatch
        XCTAssertTrue(descartar.waitForExistence(timeout: 10), "La pregunta no ofrece «Descartar». \(app.diagnostico())")
        app.cerrarGloboTocandoFuera(dentroDe: descartar)
        XCTAssertFalse(app.buttons["Descartar"].exists, "La pregunta sigue tras tocar fuera. \(app.diagnostico())")
    }

    @MainActor
    private func abrirAjustes() -> XCUIApplication {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")
        tocar(queEmpiezaPor("Ajustes", app.buttons), "No está el botón de Ajustes")
        return app
    }

    @MainActor
    private func abrirCuentaNueva(en app: XCUIApplication) {
        tocar(fila("Cuentas y tarjetas", en: app), "No está «Cuentas y tarjetas»")
        tocar(app.buttons["Nueva cuenta"].firstMatch, "No está el botón de nueva cuenta")
        XCTAssertTrue(app.textFields["Nombre"].firstMatch.waitForExistence(timeout: 10), "No se abre el formulario de cuenta")
    }

    @MainActor
    private func abrirCategoriaNueva(en app: XCUIApplication) {
        tocar(fila("Categorías", en: app), "No está «Categorías»")
        tocar(app.buttons["Nueva categoría"].firstMatch, "No está el botón de nueva categoría")
        XCTAssertTrue(app.textFields["Nombre"].firstMatch.waitForExistence(timeout: 10), "No se abre el formulario de categoría")
    }

    // MARK: Ayudas

    /// Una fila de una lista: un botón (o, si no, un texto) cuya etiqueta empieza por `texto`.
    @MainActor
    private func fila(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        let boton = queEmpiezaPor(texto, app.buttons)
        return boton.waitForExistence(timeout: 5) ? boton : queEmpiezaPor(texto, app.staticTexts)
    }

    @MainActor
    private func queEmpiezaPor(_ texto: String, _ consulta: XCUIElementQuery) -> XCUIElement {
        consulta.matching(NSPredicate(format: "label BEGINSWITH %@", texto)).firstMatch
    }

    @MainActor
    private func tocar(
        _ elemento: XCUIElement, _ mensaje: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(elemento.waitForExistence(timeout: 10), mensaje, file: file, line: line)
        // Una fila que queda fuera de la pantalla se sube hasta poder tocarla.
        var intentos = 0
        while !elemento.isHittable && intentos < 6 {
            XCUIApplication().swipeUp()
            intentos += 1
        }
        elemento.tap()
    }
}
