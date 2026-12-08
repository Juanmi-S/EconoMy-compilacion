import XCTest

/// Pantallas a las que se llega pasando por otras dos: Inicio → una cuenta → algo de esa cuenta.
/// Es el camino en el que la app se quedó colgada al abrir la ficha de un activo (auditoría,
/// A-A1): la pantalla de en medio creaba una consulta en su `init`. La ficha del activo ya la
/// recorre `BorradosUITests`; aquí va la otra pantalla con la misma forma.
///
/// Abrir la tercera pantalla no basta: la cartera se colgaba cuando la pantalla de en medio se
/// volvía a crear con la tercera abierta. Por eso aquí, además, se cambia una transacción desde
/// la tercera pantalla (cambian los datos de Inicio y de la cuenta, que se redibujan debajo) y se
/// vuelve atrás.
final class NavegacionUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testLasTransaccionesDeLaCuentaCompartidaSeAbrenDesdeInicio() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        tocar(empiezaPor: "Compartida,", en: app, "No está la cuenta compartida en Inicio")

        // «Ver las 7 transacciones de diciembre». A primeros de mes puede no haber ninguna
        // todavía: entonces se mira el mes anterior.
        let verLasTransacciones = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ver la")).firstMatch
        if !verLasTransacciones.waitForExistence(timeout: 8) {
            let mesAnterior = app.buttons["Mes anterior"].firstMatch
            XCTAssertTrue(mesAnterior.waitForExistence(timeout: 5), "La cuenta compartida no se ha abierto. \(app.diagnostico())")
            mesAnterior.tap()
        }
        tocar(empiezaPor: "Ver la", en: app, "No está el enlace a las transacciones del mes")

        // Abierta la lista del mes, el enlace ya no está y hay transacciones (un gasto, no una
        // aportación: su formulario es el de cualquier transacción).
        XCTAssertTrue(
            verLasTransacciones.waitForNonExistence(timeout: 20),
            "Las transacciones del mes no llegan a abrirse. \(app.diagnostico())")
        let unGasto = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@ AND NOT (label CONTAINS[c] %@)", "€", "aportaci")).firstMatch
        let fila = unGasto.waitForExistence(timeout: 10) ? unGasto : app.cells.firstMatch
        XCTAssertTrue(fila.waitForExistence(timeout: 5), "La lista del mes no tiene ninguna transacción. \(app.diagnostico())")
        fila.tap()

        // Se le cambia el importe y se guarda: cambian los datos de las dos pantallas de debajo.
        let importe = app.textFields["importe"].firstMatch
        XCTAssertTrue(importe.waitForExistence(timeout: 10), "La transacción no se abre al tocarla. \(app.diagnostico())")
        let anterior = (importe.value as? String) ?? ""
        // XCUITest pierde teclas de vez en cuando (tanda sobre `6d0d49c`: de «124,8» se quedó en
        // «1»). Si el teclado sigue a la vista se borra y se escribe otra vez, hasta tres veces;
        // si el teclado se ha ido es que el campo ha perdido el foco al escribir, y eso es un
        // fallo de la app.
        var intentos = 0
        while (importe.value as? String) != "77,77" && intentos < 3 {
            intentos += 1
            let actual = (importe.value as? String) ?? ""
            // Un toque al final del campo deja el cursor detrás de la última cifra.
            importe.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "El teclado no sube. \(app.diagnostico())")
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: actual.count + 2))
            app.typeText("77,77")
            XCTAssertTrue(
                app.keyboards.firstMatch.exists,
                "El campo del importe pierde el foco al escribir (intento \(intentos), valor «\((importe.value as? String) ?? "")»)")
        }
        XCTAssertEqual(
            importe.value as? String, "77,77", "El importe no se ha cambiado tras \(intentos) intentos (antes: \(anterior))")
        // Una transacción que está por revisar se guarda con «Confirmar».
        let guardar = app.buttons.matching(NSPredicate(format: "label IN %@", ["Guardar", "Confirmar"])).firstMatch
        XCTAssertTrue(guardar.waitForExistence(timeout: 5) && guardar.isEnabled, "No deja guardar el cambio. \(app.diagnostico())")
        guardar.tap()

        // La lista del mes sigue respondiendo y enseña el cambio…
        XCTAssertTrue(importe.waitForNonExistence(timeout: 15), "El formulario no se cierra al guardar. \(app.diagnostico())")
        let cambiada = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "77,77")).firstMatch
        XCTAssertTrue(cambiada.waitForExistence(timeout: 15), "La lista no enseña el importe nuevo. \(app.diagnostico())")

        // …y se puede volver a la cuenta, que sigue viva con su enlace.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(
            verLasTransacciones.waitForExistence(timeout: 20),
            "No se vuelve a la cuenta compartida tras cambiar una transacción. \(app.diagnostico())")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Toca el botón que empieza así, subiendo la pantalla hasta que se pueda tocar. Solo
    /// botones: la fila de la cuenta no existe hasta que la lista llega a ella, y mientras tanto
    /// «Compartidas», el título de su sección, es un texto que empieza igual y no lleva a nada.
    @MainActor
    private func tocar(empiezaPor texto: String, en app: XCUIApplication, _ mensaje: String) {
        let fila = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", texto)).firstMatch
        _ = fila.waitForExistence(timeout: 5)
        // La barra de pestañas de iOS 26 flota sobre el final de la lista: una fila que queda
        // debajo «se puede tocar» según XCUITest, pero el toque se lo lleva la barra. La fila
        // tiene que quedar entera por encima.
        let alto = app.windows.firstMatch.frame.height
        let pestana = app.buttons["Inicio"].firstMatch
        let borde = pestana.exists && pestana.frame.minY > alto / 2 ? pestana.frame.minY : alto - 110
        var intentos = 0
        while !(fila.exists && fila.isHittable && fila.frame.maxY <= borde) && intentos < 8 {
            app.swipeUp()
            intentos += 1
        }
        XCTAssertTrue(
            fila.exists && fila.isHittable && fila.frame.maxY <= borde,
            "\(mensaje). \(app.diagnostico())")
        fila.tap()
    }
}
