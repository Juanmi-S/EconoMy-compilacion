import XCTest

/// Pasos 7.3 y 7.4: la auditoría de accesibilidad de Xcode, pantalla por pantalla y con letra
/// de accesibilidad. Mira tres cosas: que ningún texto se corte, que la letra crezca con el
/// ajuste del iPhone y que cada elemento tenga una descripción que VoiceOver pueda leer.
///
/// Lo que marca la auditoría, averiguado con un banco de pruebas (cuatro rondas, diciembre de
/// 2026; ya no está en el código):
/// - «Letra que no crece» y «texto cortado» salen en las vistas que son otra vista con la letra
///   de accesibilidad: un `if` con un texto en una rama y un `Label` en la otra, un selector que
///   cambia de estilo. Las que cambian sin dejar de ser la misma (un estilo de `Label` que
///   esconde el icono, una disposición `AnyLayout`) pasan. Por eso `EtiquetaDeFila` es siempre
///   un `Label` y los selectores tienen un estilo fijo.
/// - Un `.monospacedDigit()` puesto sobre un grupo de textos, dentro de una vista combinada para
///   VoiceOver, también sale marcado; sin una de las dos cosas, no.
/// - La posición importa a veces: la última fila que se ve entera puede salir como «letra que no
///   crece» y dejar de salir al subir la pantalla, sin que la fila cambie. Un texto que de
///   verdad no crece no depende de dónde esté, así que un aviso en la mitad de abajo se
///   comprueba otra vez con la pantalla subida y solo cuenta si sigue saliendo. Lo que se
///   descarta queda escrito en el registro («AUDITORIA-SOLO-ABAJO»), para poder revisarlo.
/// - La tarjeta de una meta sale como «letra que no crece» esté donde esté, y su copia en el
///   banco de pruebas no. Como «no crece» es algo que se puede medir, se mide: la pantalla se
///   abre otra vez con la letra de serie y con la mayor que hay, y si el texto es más bajo con
///   la primera y más alto con la segunda, la letra crece y el aviso no cuenta. Queda en el
///   registro con sus tres alturas («AUDITORIA-CRECE»). Lo que no se encuentra con las otras
///   letras, o no cambia de alto, sigue contando.
final class AuditoriaUITests: XCTestCase {
    /// Las pantallas se abren una a una con el modo de capturas, con los datos de ejemplo.
    private static let pantallas = [
        "inicio", "movimientos", "informes", "emy", "emy-respuesta",
        "formulario", "porrevisar", "importar-extracto", "ticket",
        "ajustes", "avisos", "cuentas", "cuenta-detalle", "cuenta-compartida", "cuenta-formulario",
        "categorias", "reglas", "copia", "guia-atajo",
        "presupuestos", "recurrentes", "metas", "cartera", "activo",
        "informes-categorias", "informes-reparto", "informes-compras",
        "configuracion", "configuracion-cuentas",
        "revisar-importacion", "asignar-columnas", "importar-ticket",
        "informes-evolucion", "informes-ritmo",
    ]

    /// Una letra grande de las de Accesibilidad: es con la que se cortan los textos.
    private static let letra = "UICTContentSizeCategoryAccessibilityL"
    /// La letra con la que viene el iPhone y la mayor que se puede poner: con ellas se mide si
    /// un texto crece de verdad.
    private static let letraDeSerie = "UICTContentSizeCategoryL"
    private static let letraMayor = "UICTContentSizeCategoryAccessibilityXXXL"

    override func setUp() {
        // Se apuntan los problemas de todas las pantallas, no solo los de la primera.
        continueAfterFailure = true
    }

    @MainActor
    func testCadaPantallaPasaLaAuditoria() {
        for pantalla in Self.pantallas {
            let app = abrir(pantalla, letra: Self.letra)

            let ventana = app.windows.firstMatch.frame
            var avisos = auditar(app, ventana: ventana)
            // Qué ha pasado al subir la pantalla con cada aviso que se queda.
            var notas: [String: String] = [:]

            // Los de la mitad de abajo, otra vez con la pantalla subida.
            let abajo = avisos.filter { aviso in
                guard let marco = aviso.marco, !aviso.etiqueta.isEmpty else { return false }
                return marco.midY > ventana.midY
            }
            if !abajo.isEmpty {
                // Arrastrando despacio y soltando parado, para que la lista no siga sola.
                let desde = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                let hasta = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
                desde.press(forDuration: 0.1, thenDragTo: hasta, withVelocity: .slow, thenHoldForDuration: 0.5)
                Thread.sleep(forTimeInterval: 1)
                let subida = auditar(app, ventana: ventana)
                var soloAbajo: [Aviso] = []
                for aviso in abajo {
                    guard let marco = aviso.marco else { continue }
                    if let otraVez = subida.first(where: { $0.clave == aviso.clave }) {
                        let sitio = otraVez.marco.map { "en y \(Int($0.minY))" } ?? "sin marco"
                        notas[aviso.clave] = "con la pantalla subida sigue saliendo, \(sitio)"
                        continue
                    }
                    // Solo se descarta si el texto sigue en pantalla, más arriba, y ahí no sale.
                    let texto = app.staticTexts.matching(NSPredicate(format: "label == %@", aviso.etiqueta)).firstMatch
                    if texto.exists, texto.frame.minY >= 0, texto.frame.minY < marco.minY - 40 {
                        soloAbajo.append(aviso)
                    } else {
                        notas[aviso.clave] = "con la pantalla subida no sale, pero el texto no se ha movido o ya no se ve"
                    }
                }
                let descartadas = Set(soloAbajo.map(\.clave))
                avisos.removeAll { descartadas.contains($0.clave) }
                let clavesDeAntes = Set(abajo.map(\.clave))
                let soloSubida = subida.filter { !clavesDeAntes.contains($0.clave) }
                if !soloAbajo.isEmpty {
                    apuntar("AUDITORIA-SOLO-ABAJO \(pantalla): \(soloAbajo.count) — " + soloAbajo.map(\.linea).joined(separator: " | "))
                }
                if !soloSubida.isEmpty {
                    apuntar("AUDITORIA-SOLO-SUBIDA \(pantalla): \(soloSubida.count) — " + soloSubida.map(\.linea).joined(separator: " | "))
                }
            }

            app.terminate()

            // Lo que queda de «letra que no crece» se mide con otras dos letras.
            let porMedir = avisos.filter { $0.esDeLetra && !$0.etiqueta.isEmpty && $0.marco != nil }
            if !porMedir.isEmpty {
                let deSerie = alturas(de: porMedir, en: pantalla, letra: Self.letraDeSerie)
                let mayores = alturas(de: porMedir, en: pantalla, letra: Self.letraMayor)
                var crecen: [String] = []
                var claves: Set<String> = []
                for aviso in porMedir {
                    guard let ahora = aviso.marco?.height else { continue }
                    let antes = notas[aviso.clave].map { $0 + "; " } ?? ""
                    guard let pequena = deSerie[aviso.clave], let grande = mayores[aviso.clave] else {
                        notas[aviso.clave] = antes + "no se ha podido medir: el texto no aparece con las otras letras"
                        continue
                    }
                    let medida = "alto \(Int(pequena)) → \(Int(ahora)) → \(Int(grande))"
                    if pequena < ahora * 0.85, grande > ahora * 1.05 {
                        crecen.append("«\(aviso.etiqueta)» \(medida)")
                        claves.insert(aviso.clave)
                    } else {
                        notas[aviso.clave] = antes + "medido, y no crece: \(medida)"
                    }
                }
                avisos.removeAll { claves.contains($0.clave) }
                if !crecen.isEmpty {
                    apuntar("AUDITORIA-CRECE \(pantalla): \(crecen.count) — " + crecen.joined(separator: " | "))
                }
            }

            if !avisos.isEmpty {
                let lineas = avisos.map { aviso in aviso.linea + (notas[aviso.clave].map { " [\($0)]" } ?? "") }
                XCTFail("AUDITORIA \(pantalla): \(avisos.count) — " + lineas.joined(separator: " | "))
            }
        }
    }

    /// Abre una pantalla con el modo de capturas y la letra que se le diga.
    @MainActor
    private func abrir(_ pantalla: String, letra: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-capturas", pantalla,
            "-AppleLanguages", "(es)",
            "-AppleLocale", "es_ES",
            "-UIPreferredContentSizeCategoryName", letra,
        ]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "\(pantalla): la app no arranca")
        // Un momento para que la pantalla termine de pintarse (Emy responde con un retraso).
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 10)
        Thread.sleep(forTimeInterval: pantalla.hasPrefix("emy-") ? 4 : 1)
        return app
    }

    /// El alto de cada texto con otra letra, por la clave de su aviso. Si el texto no está a la
    /// vista se sube la pantalla a buscarlo; el que no aparece no sale en el resultado.
    @MainActor
    private func alturas(de avisos: [Aviso], en pantalla: String, letra: String) -> [String: CGFloat] {
        let app = abrir(pantalla, letra: letra)
        var alturas: [String: CGFloat] = [:]
        for aviso in avisos {
            let texto = app.staticTexts.matching(NSPredicate(format: "label == %@", aviso.etiqueta)).firstMatch
            var intentos = 0
            while !texto.exists && intentos < 4 {
                app.swipeUp()
                intentos += 1
            }
            if texto.exists { alturas[aviso.clave] = texto.frame.height }
        }
        app.terminate()
        return alturas
    }

    /// Un aviso de la auditoría: de qué tipo y de qué texto (`clave`), dónde está y la línea que
    /// lo cuenta.
    private struct Aviso {
        let clave: String
        let etiqueta: String
        let marco: CGRect?
        let linea: String
        /// Es un aviso de «letra que no crece», que es lo que se puede medir.
        var esDeLetra = false
    }

    /// Pasa la auditoría a lo que hay en pantalla y devuelve lo que no es del sistema.
    @MainActor
    private func auditar(_ app: XCUIApplication, ventana: CGRect) -> [Aviso] {
        var avisos: [Aviso] = []
        do {
            try app.performAccessibilityAudit(for: [.textClipped, .dynamicType, .sufficientElementDescription]) { problema in
                if Self.esDelSistema(problema, en: app) { return true }
                var etiqueta = ""
                var marco: CGRect?
                if let elemento = problema.element, elemento.exists {
                    etiqueta = elemento.label
                    marco = elemento.frame
                }
                avisos.append(Aviso(
                    clave: "\(problema.auditType.rawValue)|\(Self.normalizar(etiqueta))", etiqueta: etiqueta, marco: marco,
                    linea: Self.descripcion(de: problema, ventana: ventana, en: app),
                    esDeLetra: problema.auditType == .dynamicType))
                // Se apuntan todos y se sigue: el fallo se da al final, con la lista entera.
                return true
            }
        } catch {
            avisos.append(Aviso(clave: "error", etiqueta: "", marco: nil, linea: "La auditoría no ha podido terminar: \(error)"))
        }
        return avisos
    }

    /// Deja una línea en el registro de la prueba sin darla por fallada.
    @MainActor
    private func apuntar(_ linea: String) {
        XCTContext.runActivity(named: linea) { _ in }
    }

    // MARK: Lo que es del sistema

    /// Cabeceras de sección de listas y formularios que la app escribe con `Section("…")` o
    /// `header: { Text("…") }`, sin fuente propia: las pone el sistema, que no las agranda como
    /// el resto. Cada una está comprobada en el código; no se filtra ninguna otra.
    private static let cabecerasDeSeccion: Set<String> = [
        "Más detalle",         // VistaInformes
        "Gastos de la cuenta", // VistaCuentaCompartida
        "Saldo de partida",    // FormularioCuenta
        "Copia de seguridad",  // VistaAvisos
        "Cuenta",              // VistaImportarExtracto
    ]

    /// Pies de sección (`footer: { Text("…") }`), también sin fuente propia. Mismo criterio.
    private static let piesDeSeccion: Set<String> = [
        "El reparto sale de lo que aporta cada uno; sin aportaciones, a medias. Para registrar una aportación, pulsa +.",
        "Según 5 tickets de este periodo.", // VistaSeccionInforme, compras
        "La regla 50/30/20 propone dedicar como mucho el 50 % de los ingresos a necesidades y el 30 % a caprichos, y ahorrar al menos el 20 %. El grupo de cada categoría se cambia en Ajustes → Categorías.",
        "Del 28 sept al 28 nov: +1,3 %.", // VistaActivo, evolución del precio
    ]

    /// Etiquetas de controles del sistema (`DatePicker`, `LabeledContent`) sin fuente propia.
    private static let etiquetasDeControles: Set<String> = [
        "Fecha del saldo", // DatePicker de FormularioCuenta
        "Precio medio",    // LabeledContent de VistaActivo
    ]

    /// `true` si el problema es del sistema y no depende de la app, así que no se apunta.
    /// Se filtra lo mínimo: cada regla dice por qué, y lo que no encaja en ninguna se sigue apuntando.
    @MainActor
    private static func esDelSistema(_ problema: XCUIAccessibilityAuditIssue, en app: XCUIApplication) -> Bool {
        guard let elemento = problema.element, elemento.exists else { return false }
        let etiqueta = normalizar(elemento.label)
        return esDelSistema(
            tipoDeAuditoria: problema.auditType, tipoDeElemento: elemento.elementType,
            etiqueta: etiqueta, enBarra: estaEnUnaBarra(etiqueta, en: app))
    }

    /// Si hay algo con esa etiqueta dentro de una barra de navegación o de herramientas (o si es
    /// el título de una barra).
    @MainActor
    private static func estaEnUnaBarra(_ etiqueta: String, en app: XCUIApplication) -> Bool {
        guard !etiqueta.isEmpty else { return false }
        let coincide = NSPredicate(format: "label == %@ OR identifier == %@", etiqueta, etiqueta)
        return app.navigationBars[etiqueta].exists
            || app.navigationBars.descendants(matching: .any).matching(coincide).firstMatch.exists
            || app.toolbars.descendants(matching: .any).matching(coincide).firstMatch.exists
    }

    /// La etiqueta con los espacios duros (U+00A0, U+202F y U+2009) como espacios normales: el
    /// formato de números y fechas de iOS los mete, no se ven y hacen que dos textos iguales no
    /// coincidan al compararlos.
    static func normalizar(_ texto: String) -> String {
        texto.replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{2009}", with: " ")
    }

    /// Las reglas, puras para poder leerlas de un vistazo.
    static func esDelSistema(
        tipoDeAuditoria: XCUIAccessibilityAuditType, tipoDeElemento: XCUIElement.ElementType,
        etiqueta: String, enBarra: Bool
    ) -> Bool {
        let crece = tipoDeAuditoria == .dynamicType
        let cortado = tipoDeAuditoria == .textClipped
        let sinDescripcion = tipoDeAuditoria == .sufficientElementDescription

        // Las barras de navegación y de herramientas no agrandan su letra con el ajuste del
        // iPhone (para eso iOS ofrece el visor de texto grande al mantener pulsado un botón) y
        // un título largo se acorta con «…». Vale para sus botones, sus contadores y su título.
        if enBarra, tipoDeElemento == .button || tipoDeElemento == .staticText, crece || cortado {
            return true
        }
        // El campo de búsqueda de la barra lo dibuja el sistema, con su propia letra y su recorte.
        if tipoDeElemento == .searchField, crece || cortado {
            return true
        }
        // Un campo de texto sin etiqueta es el editor de texto del sistema (lo que se escribe
        // dentro, que se desplaza): Apple lo da por cortado aunque se pueda leer entero.
        if tipoDeElemento == .textField, etiqueta.isEmpty, crece || cortado {
            return true
        }
        // «16.728,67 €»: una cifra de dinero se lee bien («dieciséis mil…»), pero la heurística
        // de Apple solo reconoce palabras.
        if sinDescripcion, esUnaCifraDeDinero(etiqueta) {
            return true
        }
        // «extracto-noviembre.n43»: el nombre de un archivo es lo que el usuario eligió.
        if sinDescripcion, esUnNombreDeArchivo(etiqueta) {
            return true
        }
        // La burbuja de Emy: su descripción para VoiceOver empieza por «Emy: », para que se sepa
        // quién habla, y es más larga que el texto que se ve. La auditoría mide la descripción
        // contra el hueco del texto y lo da por cortado (comprobado en el laboratorio: un texto
        // corto con una descripción más larga sale marcado igual, y sin ella no).
        if cortado, tipoDeElemento == .staticText, etiqueta.hasPrefix("Emy: ") {
            return true
        }
        // Cabeceras, pies y etiquetas de controles del sistema, sin fuente fija en el código.
        if crece, tipoDeElemento == .staticText,
           cabecerasDeSeccion.contains(etiqueta) || piesDeSeccion.map(normalizar).contains(etiqueta)
            || etiquetasDeControles.contains(etiqueta) {
            return true
        }
        return false
    }

    /// Un importe como «16.728,67 €» o «-1.250 €»: solo cifras, signo, separadores y la moneda.
    private static func esUnaCifraDeDinero(_ texto: String) -> Bool {
        guard texto.contains("€"), texto.contains(where: \.isNumber) else { return false }
        return texto.allSatisfy { $0.isNumber || " .,-+−€\u{00A0}\u{202F}".contains($0) }
    }

    /// Un nombre de archivo como «extracto-noviembre.n43»: sin espacios y con extensión.
    private static func esUnNombreDeArchivo(_ texto: String) -> Bool {
        guard !texto.contains(" "), let punto = texto.lastIndex(of: "."), punto != texto.startIndex else { return false }
        let sufijo = texto[texto.index(after: punto)...]
        return (2...4).contains(sufijo.count) && sufijo.allSatisfy { $0.isLetter || $0.isNumber }
    }

    // MARK: Diagnóstico

    /// Qué falla y en qué elemento, en una línea: etiqueta, valor, tipo, identificador y marco
    /// (para situarlo en la pantalla); si queda a medias fuera de la ventana, si toca la barra de
    /// pestañas o los bordes, si se puede tocar, el marco de la celda que lo contiene y lo que
    /// explica Apple del problema. Sirve para comprobar a qué se debe cada aviso.
    @MainActor
    private static func descripcion(de problema: XCUIAccessibilityAuditIssue, ventana: CGRect, en app: XCUIApplication) -> String {
        let tipo: String
        switch problema.auditType {
        case .textClipped: tipo = "texto cortado"
        case .dynamicType: tipo = "letra que no crece"
        case .sufficientElementDescription: tipo = "sin descripción"
        default: tipo = "otro (\(problema.auditType.rawValue))"
        }
        var elemento = "sin elemento"
        if let encontrado = problema.element, encontrado.exists {
            let marco = encontrado.frame
            let fuera = ventana.contains(marco) ? "" : " [parcialmente fuera de la ventana]"
            var sitio: [String] = []
            let pestanas = app.tabBars.firstMatch
            if pestanas.exists, marco.maxY > pestanas.frame.minY {
                sitio.append("toca la barra de pestañas (empieza en y \(Int(pestanas.frame.minY)))")
            }
            if marco.maxY > ventana.maxY - 40 { sitio.append("a menos de 40 del borde de abajo") }
            if marco.minY < 120 { sitio.append("a menos de 120 del borde de arriba") }
            var celda = "sin celda"
            if !encontrado.label.isEmpty {
                let contiene = NSPredicate(format: "label == %@", encontrado.label)
                let contenedor = app.cells.containing(contiene).firstMatch
                if contenedor.exists {
                    let m = contenedor.frame
                    celda = "celda (x \(Int(m.minX)), y \(Int(m.minY)), \(Int(m.width)) × \(Int(m.height))) "
                        + "etiqueta «\(String(contenedor.label.prefix(80)))»"
                }
            }
            let valor = (encontrado.value as? String).map { " valor «\($0)»" } ?? ""
            let lugar = sitio.isEmpty ? "" : "[" + sitio.joined(separator: ", ") + "] "
            elemento = "«\(encontrado.label)»\(valor) tipo \(encontrado.elementType.rawValue) id «\(encontrado.identifier)» "
                + "marco (x \(Int(marco.minX)), y \(Int(marco.minY)), \(Int(marco.width)) × \(Int(marco.height))) "
                + "ventana \(Int(ventana.width)) × \(Int(ventana.height))\(fuera) "
                + "tocable \(encontrado.isHittable) \(lugar)\(celda)"
        }
        let detalle = String(problema.detailedDescription.prefix(200))
        return "[\(tipo)] \(problema.compactDescription): \(elemento) detalle «\(detalle)»"
    }
}
