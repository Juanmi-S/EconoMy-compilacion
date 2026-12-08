import XCTest

/// Paso 4.3: borrar algo desde su ficha vuelve a la lista sin que la app se cierre. Antes se
/// borraba con la ficha delante, que seguía leyendo un dato que ya no existía.
final class BorradosUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testBorrarUnActivoDesdeSuFichaVuelveALaCartera() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        tocar(fila("Inversiones", en: app), en: app, "No está la cuenta de inversión en Inicio")
        tocar(fila("Bitcoin", en: app), en: app, "No está Bitcoin en la cartera")
        tocar(app.buttons["Editar"].firstMatch, en: app, "La ficha del activo no tiene «Editar»")
        tocar(app.buttons["Borrar activo"].firstMatch, en: app, "El formulario no tiene «Borrar activo»")
        tocar(app.buttons["Borrar activo y operaciones"].firstMatch, en: app, "No sale la confirmación")

        // De vuelta en la cartera, sin Bitcoin y con lo demás.
        XCTAssertTrue(fila("Bitcoin", en: app).waitForNonExistence(timeout: 15), "Bitcoin sigue en la cartera")
        XCTAssertTrue(fila("MSCI World", en: app).waitForExistence(timeout: 10), "No se ha vuelto a la cartera")
        XCTAssertFalse(app.buttons["Borrar activo"].exists)
        XCTAssertEqual(app.state, .runningForeground, "La app se ha cerrado al borrar el activo")
    }

    @MainActor
    func testEliminarUnaCuentaDesdeLaListaYDesdeSuFicha() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        // Desde la lista de cuentas: una recién creada, sin transacciones.
        tocar(queEmpiezaPor("Ajustes", app.buttons), en: app, "No está el botón de Ajustes")
        tocar(fila("Cuentas y tarjetas", en: app), en: app, "No está «Cuentas y tarjetas»")
        crearCuenta("Provisional", compartida: false, en: app)
        tocar(fila("Provisional", en: app), en: app, "La cuenta nueva no aparece en la lista")
        eliminarLaCuentaAbierta(en: app)
        XCTAssertTrue(fila("Provisional", en: app).waitForNonExistence(timeout: 15), "La cuenta sigue en la lista")
        XCTAssertEqual(app.state, .runningForeground, "La app se ha cerrado al eliminar la cuenta")

        // Desde su ficha: una cuenta compartida recién creada.
        crearCuenta("Casa nueva", compartida: true, en: app)
        XCTAssertTrue(fila("Casa nueva", en: app).waitForExistence(timeout: 10), "La cuenta compartida no aparece en la lista")
        atras(en: app)
        atras(en: app)
        tocar(fila("Casa nueva", en: app), en: app, "La cuenta compartida no aparece en Inicio")
        tocar(app.buttons["Editar"].firstMatch, en: app, "La ficha de la cuenta no tiene «Editar»")
        eliminarLaCuentaAbierta(en: app)

        // De vuelta en Inicio, sin la cuenta.
        XCTAssertTrue(fila("Casa nueva", en: app).waitForNonExistence(timeout: 15), "La cuenta sigue en Inicio")
        XCTAssertTrue(queEmpiezaPor("Ajustes", app.buttons).waitForExistence(timeout: 10), "No se ha vuelto a Inicio")
        XCTAssertEqual(app.state, .runningForeground, "La app se ha cerrado al eliminar la cuenta desde su ficha")
    }

    /// Una cuenta corriente (no compartida) borrada desde su ficha de Inicio: la ficha tiene que
    /// salir antes del borrado, o se queda leyendo una cuenta que ya no existe.
    @MainActor
    func testEliminarUnaCuentaCorrienteDesdeSuFichaDeInicio() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        // Una cuenta nueva, sin transacciones ni compartida.
        tocar(queEmpiezaPor("Ajustes", app.buttons), en: app, "No está el botón de Ajustes")
        tocar(fila("Cuentas y tarjetas", en: app), en: app, "No está «Cuentas y tarjetas»")
        crearCuenta("De paso", compartida: false, en: app)
        XCTAssertTrue(fila("De paso", en: app).waitForExistence(timeout: 10), "La cuenta no aparece en la lista")
        atras(en: app)
        atras(en: app)

        // Su ficha de Inicio, «Editar» y borrarla desde ahí.
        tocar(fila("De paso", en: app), en: app, "La cuenta no aparece en Inicio")
        tocar(app.buttons["Editar"].firstMatch, en: app, "La ficha de la cuenta no tiene «Editar»")
        eliminarLaCuentaAbierta(en: app)

        // De vuelta en Inicio, sin la cuenta.
        XCTAssertTrue(fila("De paso", en: app).waitForNonExistence(timeout: 15), "La cuenta sigue en Inicio")
        XCTAssertTrue(queEmpiezaPor("Ajustes", app.buttons).waitForExistence(timeout: 10), "No se ha vuelto a Inicio")
        XCTAssertEqual(app.state, .runningForeground, "La app se ha cerrado al borrar la cuenta desde su ficha")
    }

    /// Una categoría sin transacciones ya no se va con un toque: antes se pregunta, y cancelar
    /// la deja donde estaba. (Si tiene transacciones, el camino es otro: se elige a cuál pasan.)
    @MainActor
    func testBorrarUnaCategoriaSinTransaccionesPregunta() {
        let app = XCUIApplication.dePruebas()
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        tocar(queEmpiezaPor("Ajustes", app.buttons), en: app, "No está el botón de Ajustes")
        tocar(fila("Categorías", en: app), en: app, "No está «Categorías» en Ajustes")

        // Una categoría nueva: no tiene transacciones.
        tocar(app.buttons["Nueva categoría"].firstMatch, en: app, "No está el botón de nueva categoría")
        let campoNombre = app.textFields["Nombre"].firstMatch
        XCTAssertTrue(campoNombre.waitForExistence(timeout: 10), "No se abre el formulario de categoría")
        campoNombre.tap()
        campoNombre.typeText("Sin uso")
        app.buttons["Guardar"].firstMatch.tap()
        XCTAssertTrue(campoNombre.waitForNonExistence(timeout: 10), "El formulario de categoría no se cierra al guardar")
        // La categoría nueva va al final de «Gastos»: la lista carga las filas al verlas, así que
        // hay que subirla hasta ella antes de buscarla.
        let sinUso = filaDeLista("Sin uso", en: app)
        XCTAssertTrue(sinUso.exists, "La categoría nueva no aparece en la lista. \(app.diagnostico())")

        // Borrar y cancelar: sale la pregunta y la categoría sigue.
        desplazar(hasta: sinUso, en: app)
        sinUso.swipeLeft()
        tocar(app.buttons["Borrar"].firstMatch, en: app, "El deslizar no ofrece «Borrar»")
        XCTAssertTrue(
            app.staticTexts["¿Borrar la categoría «Sin uso»?"].waitForExistence(timeout: 10), "No sale la pregunta")
        XCTAssertTrue(fila("Sin uso", en: app).exists, "La categoría se ha ido antes de confirmar")
        // En iOS 26 la pregunta es un globo sin «Cancelar»: se cierra tocando fuera.
        let borrarCategoria = app.buttons["Borrar categoría"].firstMatch
        XCTAssertTrue(borrarCategoria.waitForExistence(timeout: 10),
                      "La pregunta no ofrece «Borrar categoría». \(app.diagnostico())")
        app.cerrarGloboTocandoFuera(dentroDe: borrarCategoria)
        XCTAssertTrue(app.staticTexts["¿Borrar la categoría «Sin uso»?"].waitForNonExistence(timeout: 10), "La pregunta no se cierra")
        XCTAssertTrue(fila("Sin uso", en: app).exists, "Cancelar ha borrado la categoría")

        // Borrar y aceptar: ahora sí se va.
        let otraVez = filaDeLista("Sin uso", en: app)
        XCTAssertTrue(otraVez.exists, "La categoría ya no está en la lista. \(app.diagnostico())")
        otraVez.swipeLeft()
        tocar(app.buttons["Borrar"].firstMatch, en: app, "El deslizar no ofrece «Borrar»")
        XCTAssertTrue(
            app.staticTexts["¿Borrar la categoría «Sin uso»?"].waitForExistence(timeout: 10), "No vuelve a salir la pregunta")
        tocar(app.buttons["Borrar categoría"].firstMatch, en: app, "La pregunta no tiene «Borrar categoría»")
        XCTAssertTrue(fila("Sin uso", en: app).waitForNonExistence(timeout: 15), "La categoría sigue en la lista")
        XCTAssertEqual(app.state, .runningForeground, "La app se ha cerrado al borrar la categoría")
    }

    // MARK: Pasos

    @MainActor
    private func crearCuenta(_ nombre: String, compartida: Bool, en app: XCUIApplication) {
        tocar(app.buttons["Nueva cuenta"].firstMatch, en: app, "No está el botón de nueva cuenta")
        let campoNombre = app.textFields["Nombre"].firstMatch
        XCTAssertTrue(campoNombre.waitForExistence(timeout: 10), "No se abre el formulario de cuenta")
        campoNombre.tap()
        campoNombre.typeText(nombre)
        let campoSaldo = app.textFields["Saldo"].firstMatch
        campoSaldo.tap()
        campoSaldo.typeText("0")
        if compartida {
            let interruptor = app.switches["Cuenta compartida con tu pareja"].firstMatch
            desplazar(hasta: interruptor, en: app)
            XCTAssertTrue(interruptor.exists, "No está el interruptor de cuenta compartida")
            // El interruptor está en el borde derecho de la fila.
            interruptor.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            if (interruptor.value as? String) != "1" { interruptor.switches.firstMatch.tap() }
            XCTAssertEqual(interruptor.value as? String, "1", "La cuenta no se ha marcado como compartida")
        }
        app.buttons["Guardar"].firstMatch.tap()
        XCTAssertTrue(campoNombre.waitForNonExistence(timeout: 10), "El formulario de cuenta no se cierra al guardar")
    }

    @MainActor
    private func eliminarLaCuentaAbierta(en app: XCUIApplication) {
        let abre = app.buttons["Borrar cuenta"].firstMatch
        desplazar(hasta: abre, en: app)
        XCTAssertTrue(abre.exists, "El formulario no tiene «Borrar cuenta». \(app.diagnostico())")
        let marcoDelQueAbre = abre.frame
        abre.tap()
        // La pregunta lleva el nombre de la cuenta: «¿Borrar la cuenta «…»?».
        let pregunta = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "¿Borrar la cuenta «")).firstMatch
        XCTAssertTrue(pregunta.waitForExistence(timeout: 10),
                      "No sale la confirmación. \(app.diagnostico())")
        // La pregunta tiene un botón con el mismo nombre: se toca el que se pueda tocar y no sea el que la abrió.
        app.tocarElTocable("Borrar cuenta", distintoDe: marcoDelQueAbre)
    }

    @MainActor
    private func atras(en app: XCUIApplication) {
        let boton = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(boton.waitForExistence(timeout: 10), "No hay botón de volver")
        boton.tap()
    }

    // MARK: Ayudas

    /// Una fila de una lista: un botón (o, si no, un texto) cuya etiqueta empieza por `texto`.
    @MainActor
    private func fila(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        let boton = queEmpiezaPor(texto, app.buttons)
        // Se le da tiempo a la pantalla a aparecer antes de conformarse con un texto.
        return boton.waitForExistence(timeout: 5) ? boton : queEmpiezaPor(texto, app.staticTexts)
    }

    /// Una fila de una lista larga: sube la pantalla hasta que sale (las listas no tienen las filas
    /// de fuera de la pantalla) y devuelve el botón o, si no lo hay, el texto con esa etiqueta.
    @MainActor
    private func filaDeLista(_ texto: String, en app: XCUIApplication) -> XCUIElement {
        let boton = queEmpiezaPor(texto, app.buttons)
        let suelto = queEmpiezaPor(texto, app.staticTexts)
        var intentos = 0
        while !(boton.exists && boton.isHittable) && !(suelto.exists && suelto.isHittable) && intentos < 8 {
            app.swipeUp()
            intentos += 1
        }
        return boton.exists ? boton : suelto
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
