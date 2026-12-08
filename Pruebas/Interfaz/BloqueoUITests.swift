import UIKit
import XCTest

/// Paso 5.1 (B4): el bloqueo se pinta en una ventana propia, por encima de las hojas. Antes
/// era una capa de la pantalla y una hoja abierta seguía a la vista y se podía usar.
final class BloqueoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testConUnaHojaAbiertaElBloqueoLoTapaTodo() {
        // Face ID: sí al arrancar, no al volver (se queda bloqueada) y sí al tocar el botón.
        // El minuto del bloqueo se acorta a 3 segundos.
        let app = XCUIApplication.dePruebas(bloqueo: true, autenticacion: "si,no,si", margenDeBloqueo: 3)
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        // Una hoja abierta: una cuenta nueva a medio escribir.
        tocar(queEmpiezaPor("Ajustes", app.buttons), en: app, "No está el botón de Ajustes")
        tocar(queEmpiezaPor("Cuentas y tarjetas", app.buttons), en: app, "No está «Cuentas y tarjetas»")
        tocar(app.buttons["Nueva cuenta"].firstMatch, en: app, "No está el botón de nueva cuenta")
        let nombre = app.textFields["Nombre"].firstMatch
        XCTAssertTrue(nombre.waitForExistence(timeout: 10), "No se abre el formulario de cuenta")
        nombre.tap()
        nombre.typeText("Secreta")

        // Salir y volver pasado el margen.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 6)
        app.activate()

        let aviso = app.staticTexts["EconoMy está bloqueada"]
        XCTAssertTrue(aviso.waitForExistence(timeout: 15), "La app no se bloquea al volver")
        // Nada de lo de debajo se puede leer ni tocar: ni la hoja ni las pestañas.
        XCTAssertFalse(nombre.exists, "La hoja se lee por debajo del bloqueo")
        XCTAssertFalse(app.buttons["Guardar"].exists, "El botón de la hoja se lee por debajo del bloqueo")
        XCTAssertFalse(app.buttons["Inicio"].exists, "Las pestañas se leen por debajo del bloqueo")

        app.buttons["Desbloquear con Face ID"].firstMatch.tap()
        XCTAssertTrue(aviso.waitForNonExistence(timeout: 10), "El bloqueo no se quita tras identificarse")
        // La hoja sigue como estaba.
        XCTAssertTrue(nombre.waitForExistence(timeout: 10), "La hoja ha desaparecido tras el bloqueo")
        XCTAssertEqual(nombre.value as? String, "Secreta", "Lo escrito en la hoja se ha perdido")
    }

    @MainActor
    func testVolverEnseguidaNoBloquea() {
        let app = XCUIApplication.dePruebas(bloqueo: true, autenticacion: "si", margenDeBloqueo: 30)
        app.launch()
        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 30), "No aparece la pestaña Inicio")

        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()

        XCTAssertTrue(app.buttons["Inicio"].firstMatch.waitForExistence(timeout: 15), "No se vuelve a Inicio")
        XCTAssertFalse(app.staticTexts["EconoMy está bloqueada"].exists, "Se ha bloqueado antes del margen")
    }

    @MainActor
    func testAbrirEnEconoMyBloqueadaEsperaAlDesbloqueo() throws {
        // Un PDF inventado, como el ticket que llega por correo.
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 300, height: 400)).pdfData { contexto in
            contexto.beginPage()
            ("SUPER LA PLAZA\nTOTAL 12,50" as NSString).draw(at: CGPoint(x: 20, y: 20), withAttributes: nil)
        }
        let archivo = FileManager.default.temporaryDirectory.appending(path: "ticket-de-prueba.pdf")
        try pdf.write(to: archivo)

        // Face ID falla al arrancar: la app se queda bloqueada.
        let app = XCUIApplication.dePruebas(bloqueo: true, autenticacion: "no,si")
        app.launch()
        let aviso = app.staticTexts["EconoMy está bloqueada"]
        XCTAssertTrue(aviso.waitForExistence(timeout: 30), "La app no arranca bloqueada")

        app.open(archivo)
        XCTAssertTrue(aviso.waitForExistence(timeout: 30), "La app no sigue bloqueada al recibir el archivo")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(app.navigationBars["Importar ticket"].exists, "La importación se ve con la app bloqueada")
        XCTAssertFalse(app.staticTexts["Importar ticket"].exists, "La importación se lee con la app bloqueada")

        // Al identificarse, la importación que esperaba aparece.
        app.buttons["Desbloquear con Face ID"].firstMatch.tap()
        XCTAssertTrue(aviso.waitForNonExistence(timeout: 10), "El bloqueo no se quita tras identificarse")
        XCTAssertTrue(
            app.navigationBars["Importar ticket"].waitForExistence(timeout: 15),
            "La importación no aparece tras desbloquear")
    }

    // MARK: Ayudas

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
