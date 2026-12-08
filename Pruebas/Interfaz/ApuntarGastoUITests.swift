import XCTest

/// Paso 7.6: apuntar un gasto a mano costaba siete toques (el «+» era un menú, el importe no
/// tenía el foco y solo se podía desde Transacciones). Ahora son cuatro, y desde Inicio.
final class ApuntarGastoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testDeInicioAGastoGuardadoEnCuatroToques() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        // Toque 1: el «+» de Inicio abre el formulario, sin menú por medio.
        tocar(app.buttons["Añadir transacción"].firstMatch, "Inicio no tiene «+»")
        let importe = app.textFields["importe"].firstMatch
        XCTAssertTrue(importe.waitForExistence(timeout: 10),
                      "El «+» de Inicio no abre el formulario. \(app.diagnostico())")

        // El importe ya tiene el foco: se escribe sin tocar el campo.
        XCTAssertTrue(esperar(10) { (importe.value(forKey: "hasKeyboardFocus") as? Bool) == true },
                      "El importe no tiene el foco al abrir")
        // Con el foco ya puesto, el teclado todavía puede estar subiendo (o volviendo a subir si el
        // foco se pide dos veces mientras la hoja se presenta): lo tecleado antes se pierde.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "El teclado no sube al abrir. \(app.diagnostico())")
        XCTAssertTrue(esperar(10) { (importe.value(forKey: "hasKeyboardFocus") as? Bool) == true },
                      "El importe pierde el foco al subir el teclado")
        app.typeText("12,34")
        XCTAssertEqual(importe.value as? String, "12,34", "Lo tecleado no ha ido al importe")

        // El teclado numérico tiene «Listo».
        XCTAssertTrue(app.buttons["Listo"].firstMatch.waitForExistence(timeout: 5), "El teclado numérico no tiene «Listo»")

        // Con algo escrito, «Cancelar» pregunta antes de perderlo. (No cuenta entre los cuatro.)
        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        // En iOS 26 la pregunta es un globo sin botón de cancelar: se ve por «Descartar» y se cierra tocando fuera.
        let descartar = app.buttons["Descartar"].firstMatch
        XCTAssertTrue(descartar.waitForExistence(timeout: 10),
                      "«Cancelar» no pregunta antes de perder lo escrito. \(app.diagnostico())")
        app.cerrarGloboTocandoFuera(dentroDe: descartar)
        XCTAssertFalse(app.buttons["Descartar"].exists, "La pregunta sigue tras tocar fuera. \(app.diagnostico())")
        XCTAssertEqual(importe.value as? String, "12,34", "Al seguir editando se ha perdido el importe")

        // Toques 2 y 3: la categoría. En iOS 26 el texto «Categoría» de la fila no se deja tocar
        // (lo que se toca es el botón del selector, que lleva el valor): se busca el botón y, si
        // no lo hay, se toca la fila por su posición.
        let delSelector = NSPredicate(
            format: "label BEGINSWITH %@ OR label CONTAINS %@ OR value CONTAINS %@", "Categoría", "Sin categoría", "Sin categoría")
        let selector = app.buttons.matching(delSelector).firstMatch
        let texto = app.staticTexts["Categoría"].firstMatch
        if !(selector.exists && selector.isHittable) && !(texto.exists && texto.isHittable) { app.swipeUp() }
        if selector.waitForExistence(timeout: 5), selector.isHittable {
            selector.tap()
        } else {
            XCTAssertTrue(texto.waitForExistence(timeout: 10), "No está el selector de categoría. \(app.diagnostico())")
            // A la derecha de la fila, donde está el valor del selector.
            texto.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .withOffset(CGVector(dx: 200, dy: 0)).tap()
        }
        let supermercado = app.buttons["Supermercado"].firstMatch
        XCTAssertTrue(supermercado.waitForExistence(timeout: 10),
                      "El selector no ofrece «Supermercado». \(app.diagnostico())")
        supermercado.tap()

        // Toque 4: guardar.
        let guardar = app.buttons["Guardar"].firstMatch
        XCTAssertTrue(guardar.isEnabled, "Con importe no deja guardar")
        guardar.tap()

        // De vuelta en Inicio, y el gasto está en Transacciones.
        XCTAssertTrue(esperar(10) { !importe.exists }, "El formulario no se cierra al guardar")
        tocar(app.buttons["Transacciones"].firstMatch, "No está la pestaña Transacciones")
        XCTAssertTrue(queContiene("12,34", en: app).waitForExistence(timeout: 10), "El gasto no aparece en Transacciones")
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testElMasDeTransaccionesAbreElFormularioDeUnToque() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")
        tocar(app.buttons["Transacciones"].firstMatch, "No está la pestaña Transacciones")

        // Un toque: el formulario, no un menú.
        tocar(app.buttons["Añadir transacción"].firstMatch, "No está el botón de añadir")
        XCTAssertTrue(app.textFields["importe"].firstMatch.waitForExistence(timeout: 10),
                      "Un toque en «Añadir» no abre el formulario. \(app.diagnostico())")

        // Sin nada escrito, «Cancelar» cierra sin preguntar.
        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        XCTAssertTrue(esperar(10) { !app.textFields["importe"].exists }, "«Cancelar» no cierra un formulario vacío")
        XCTAssertFalse(app.buttons["Descartar"].exists, "Pregunta sin haber nada que perder. \(app.diagnostico())")

        // Las importaciones están en su propio botón, «Importar», que abre un menú con un toque.
        tocar(app.buttons["Importar"].firstMatch, "No está el botón «Importar»")
        let extracto = app.buttons["Importar extracto del banco"].firstMatch
        XCTAssertTrue(extracto.waitForExistence(timeout: 10),
                      "«Importar» no ofrece el extracto del banco. \(app.diagnostico())")
        app.cerrarGloboTocandoFuera(dentroDe: extracto)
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
