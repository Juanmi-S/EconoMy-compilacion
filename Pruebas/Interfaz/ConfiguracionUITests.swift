import XCTest

/// Paso 6.12: la configuración inicial, entera, como la describe el Flujo: bienvenida, Face ID,
/// cuentas, tarjetas, categorías, Apple Intelligence, copia de seguridad y el Atajo de Apple
/// Pay. Al terminar se entra en Inicio con el patrimonio de partida.
final class ConfiguracionUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testRecorridoCompletoHastaInicio() {
        // Sin configurar, la app arranca vacía: lo que salga en Inicio es lo que se ha puesto aquí.
        let app = XCUIApplication.dePruebas(configurada: false)
        app.launch()

        tocar(app.buttons["Empezar"].firstMatch, "No aparece la bienvenida", espera: 30)

        // 1. Face ID.
        esperar(app.switches["Bloquear con Face ID"].firstMatch, "Tras la bienvenida no va el paso de Face ID")
        siguiente(app)

        // 2. Cuentas: el saldo de la primera.
        let saldo = app.textFields["Saldo, por ejemplo 1250,30"].firstMatch
        esperar(saldo, "Tras Face ID no va el paso de las cuentas")
        XCTAssertTrue(queContiene("Fecha del saldo", en: app).exists, "El saldo no lleva su fecha")
        saldo.tap()
        saldo.typeText("12500,30")
        siguiente(app)

        // 3. Tarjetas. Volver atrás no pierde lo escrito.
        let tarjeta = app.textFields["Nombre de la tarjeta en Cartera"].firstMatch
        esperar(tarjeta, "Tras las cuentas no va el paso de las tarjetas")
        tocar(app.buttons["Atrás"].firstMatch, "No se puede volver atrás")
        esperar(saldo, "«Atrás» no vuelve a las cuentas")
        XCTAssertEqual(saldo.value as? String, "12500,30", "Al volver atrás se ha perdido el saldo")
        siguiente(app)
        esperar(tarjeta, "No se vuelve a las tarjetas")
        siguiente(app)

        // 4. Categorías.
        esperar(app.switches["Supermercado"].firstMatch, "Tras las tarjetas no van las categorías")
        siguiente(app)

        // 5. Apple Intelligence: su estado.
        esperar(queContiene("Disponible", en: app), "Tras las categorías no va el estado de Apple Intelligence")
        siguiente(app)

        // 6. Copia de seguridad.
        esperar(app.switches["Recordármelo cada semana"].firstMatch, "Tras Apple Intelligence no va la copia de seguridad")
        siguiente(app)

        // 7. El Atajo de Apple Pay, y fin.
        let terminar = app.buttons["Terminar"].firstMatch
        esperar(terminar, "Tras la copia no va la guía del Atajo")
        XCTAssertTrue(queContiene("Abre Atajos", en: app).exists, "El último paso no trae los pasos del Atajo")
        terminar.tap()

        // Inicio, con el patrimonio de partida y las dos cuentas; nada de los datos de ejemplo.
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 20), "Al terminar no se entra en Inicio")
        XCTAssertTrue(app.staticTexts["Patrimonio neto"].firstMatch.waitForExistence(timeout: 10), "Inicio no enseña el patrimonio")
        XCTAssertTrue(queContiene("12.500,30", en: app).exists, "El patrimonio de partida no es el saldo que se puso")
        XCTAssertTrue(queContiene("Cuenta corriente", en: app).exists, "Falta la primera cuenta en Inicio")
        XCTAssertTrue(queContiene("Cuenta de ahorro", en: app).exists, "Falta la segunda cuenta en Inicio")
        XCTAssertFalse(app.staticTexts["Nómina"].exists, "Se han colado los datos de ejemplo")
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: Ayudas

    @MainActor
    private func queContiene(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", texto)).firstMatch
    }

    @MainActor
    private func esperar(_ elemento: XCUIElement, _ mensaje: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(elemento.waitForExistence(timeout: 10), mensaje, file: file, line: line)
    }

    @MainActor
    private func tocar(
        _ elemento: XCUIElement, _ mensaje: String, espera: TimeInterval = 10,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(elemento.waitForExistence(timeout: espera), mensaje, file: file, line: line)
        elemento.tap()
    }

    @MainActor
    private func siguiente(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let boton = app.buttons["Siguiente"].firstMatch
        XCTAssertTrue(boton.waitForExistence(timeout: 10), "No está «Siguiente»", file: file, line: line)
        XCTAssertTrue(boton.isEnabled, "«Siguiente» no deja seguir", file: file, line: line)
        boton.tap()
    }
}
