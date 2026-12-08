import XCTest

/// Paso 6.10: un extracto en CSV con cabeceras que la app no conoce. Antes decía «no se
/// reconocen las columnas» y no había nada que hacer; ahora deja elegirlas y sigue.
final class ColumnasUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testImportarUnCSVDeCabecerasRaras() {
        let app = XCUIApplication.dePruebas()
        // Las pruebas no pueden usar el selector de archivos de iOS: el extracto va en el entorno.
        app.launchEnvironment["EXTRACTO_DE_PRUEBA"] = [
            "Banco Azul;Cuenta 1234;;;",
            "Cuándo;Qué;Cuánto;Queda;Ref",
            "05/11/2026;SUPER LA PLAZA;-23,40;976,60;A1",
            "06/11/2026;GIMNASIO CENTRO;-35,00;941,60;A2",
            "07/11/2026;NOMINA;1.500,00;2.441,60;A3",
            "08/11/2026;CAFE;-1,50;2.440,10;A4",
        ].joined(separator: "\n")
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        // Transacciones → Añadir → Importar extracto del banco → Elegir archivo.
        tocar(app.buttons["Transacciones"].firstMatch, "No está la pestaña Transacciones")
        // «Importar» es un menú que se abre con un toque; «Añadir» apunta una transacción.
        tocar(app.buttons["Importar"].firstMatch, "No está el botón «Importar»")
        tocar(app.buttons["Importar extracto del banco"].firstMatch, "El menú no ofrece importar un extracto")
        XCTAssertTrue(app.navigationBars["Importar extracto"].waitForExistence(timeout: 10), "No se abre «Importar extracto»")
        tocar(app.buttons["Elegir archivo"].firstMatch, "No está «Elegir archivo»")

        // En vez de un error, la hoja para decir cuál es cada columna, ya con una propuesta.
        XCTAssertTrue(
            app.navigationBars["Columnas del archivo"].waitForExistence(timeout: 10),
            "No se ofrece asignar las columnas")
        XCTAssertTrue(queContiene("Cuándo", en: app).exists, "No se ven las cabeceras del archivo")
        XCTAssertTrue(queContiene("4 transacciones", en: app).waitForExistence(timeout: 10), "No se ve cómo se leería")
        let usar = app.buttons["Usar"].firstMatch
        XCTAssertTrue(usar.isEnabled, "Con la propuesta no deja seguir")
        usar.tap()

        // De vuelta, el archivo está leído y las columnas se pueden cambiar.
        XCTAssertTrue(queContiene("extracto-de-prueba.csv", en: app).waitForExistence(timeout: 10), "El archivo no queda elegido")
        XCTAssertTrue(queContiene("4 líneas", en: app).exists, "No se han leído las cuatro filas")
        XCTAssertTrue(app.buttons["Cambiar columnas"].firstMatch.exists, "No se pueden cambiar las columnas")
        XCTAssertFalse(queContiene("No se reconocen las columnas", en: app).exists, "Sigue saliendo el error de antes")
        XCTAssertEqual(app.state, .runningForeground)

        // Y se pueden volver a tocar: la hoja se abre con lo elegido.
        app.buttons["Cambiar columnas"].firstMatch.tap()
        XCTAssertTrue(
            app.navigationBars["Columnas del archivo"].waitForExistence(timeout: 10),
            "«Cambiar columnas» no abre la hoja")
        tocar(app.buttons["Cancelar"].firstMatch, "No está «Cancelar»")
        XCTAssertTrue(queContiene("4 líneas", en: app).waitForExistence(timeout: 10), "Al cancelar se ha perdido el archivo")
    }

    // MARK: Ayudas

    @MainActor
    private func queContiene(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", texto)).firstMatch
    }

    @MainActor
    private func tocar(_ elemento: XCUIElement, _ mensaje: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(elemento.waitForExistence(timeout: 10), mensaje, file: file, line: line)
        elemento.tap()
    }
}
