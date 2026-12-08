import XCTest

extension XCUIApplication {
    /// La app en modo de pruebas: datos inventados en memoria, en español y con un
    /// autenticador falso en lugar de Face ID.
    ///
    /// - Parameters:
    ///   - configurada: `false` para empezar por la configuración inicial.
    ///   - bloqueo: si «Bloquear con Face ID» está activado.
    ///   - autenticacion: lo que responde el autenticador falso, por orden: "no,si".
    @MainActor
    static func dePruebas(
        configurada: Bool = true, bloqueo: Bool = false, autenticacion: String = "si", margenDeBloqueo: Int? = nil
    ) -> XCUIApplication {
        let app = XCUIApplication()
        // El minuto del bloqueo se puede acortar para no tener la prueba un minuto esperando.
        let margen = margenDeBloqueo.map { ["-margenDeBloqueoDePrueba", String($0)] } ?? []
        app.launchArguments = margen + [
            "-pruebas",
            "-configuracionDePrueba", configurada ? "si" : "no",
            "-bloqueoDePrueba", bloqueo ? "si" : "no",
            "-autenticacionDePrueba", autenticacion,
            "-AppleLanguages", "(es)",
            "-AppleLocale", "es_ES",
        ]
        return app
    }
}

// MARK: Ayudas comunes para diálogos y globos de iOS 26

extension XCUIApplication {
    /// Una línea con lo que hay en pantalla: las etiquetas de los primeros botones y textos.
    /// Va en los mensajes de los `XCTAssert` delicados, para que el registro diga qué se veía.
    @MainActor
    func diagnostico() -> String {
        let botones = buttons.allElementsBoundByIndex.prefix(40).map(\.label).joined(separator: " | ")
        let textos = staticTexts.allElementsBoundByIndex.prefix(25).map(\.label).joined(separator: " | ")
        return "[Botones: \(botones)] [Textos: \(textos)]"
    }

    /// Toca el primer botón con esa etiqueta que se pueda tocar, sea cual sea su posición entre los
    /// que coinciden. Sirve cuando el botón de un diálogo se llama igual que el que lo abrió.
    ///
    /// - Parameters:
    ///   - etiqueta: etiqueta exacta del botón.
    ///   - fueraDeBarras: ignora los botones que están sobre una barra de navegación o de herramientas.
    ///   - distintoDe: el marco de un botón que no vale (normalmente, el que abrió el diálogo).
    ///   - espera: segundos que se espera a que alguno sea tocable.
    @MainActor
    func tocarElTocable(
        _ etiqueta: String, fueraDeBarras: Bool = false, distintoDe marcoExcluido: CGRect? = nil,
        espera: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line
    ) {
        let consulta = buttons.matching(NSPredicate(format: "label == %@", etiqueta))
        let inicio = Date()
        let limite = inicio.addingTimeInterval(espera)
        var coincidentes = 0
        repeat {
            let barras = navigationBars.allElementsBoundByIndex.map(\.frame)
                + toolbars.allElementsBoundByIndex.map(\.frame)
            coincidentes = consulta.count
            // Uno que se puede tocar pero cae en lo excluido: el globo de iOS 26 sale del botón
            // que lo abre y puede quedar justo encima de él (o de la barra).
            var descartado: XCUIElement?
            for indice in 0..<coincidentes {
                let boton = consulta.element(boundBy: indice)
                guard boton.exists, boton.isHittable else { continue }
                let marco = boton.frame
                let enBarra = barras.contains { $0.contains(CGPoint(x: marco.midX, y: marco.midY)) }
                let esElExcluido = marcoExcluido.map { Self.marcosParecidos(marco, $0) } ?? false
                if (fueraDeBarras && enBarra) || esElExcluido {
                    descartado = boton
                    continue
                }
                boton.tap()
                return
            }
            // Si pasados unos segundos el único tocable es el descartado, es el del globo: el
            // botón que abrió la pregunta no se puede tocar mientras la pregunta está delante.
            if let descartado, coincidentes > 1, Date().timeIntervalSince(inicio) > 3 {
                descartado.tap()
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        } while Date() < limite
        XCTFail(
            "Ningún botón «\(etiqueta)» se puede tocar (coincidían \(coincidentes)). \(diagnostico())",
            file: file, line: line)
    }

    /// Cierra un globo (el `confirmationDialog` de iOS 26 en iPhone) tocando fuera de él.
    /// `elemento` tiene que estar DENTRO del globo; deja de existir cuando el globo se cierra.
    /// Devuelve `true` si el globo se ha cerrado.
    ///
    /// El punto se elige con los marcos que hay en ese momento: nunca cae en el teclado ni en su
    /// barra de sugerencias (tocar ahí acepta la palabra y añade un espacio a lo escrito), ni en
    /// las barras de navegación, de pestañas o de herramientas, ni cerca del globo. De los puntos
    /// libres se toca el más alejado del globo; si no basta, el siguiente que esté lejos del primero.
    @MainActor
    @discardableResult
    func cerrarGloboTocandoFuera(
        dentroDe elemento: XCUIElement, file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        guard elemento.exists else {
            XCTFail("El globo no está abierto. \(diagnostico())", file: file, line: line)
            return false
        }
        let pantalla = frame
        let delGlobo = marcoDelGlobo(dentroDe: elemento)
        let candidatos = Self.puntosLibres(pantalla: pantalla, prohibidos: zonasProhibidas(), globo: delGlobo)

        var intentados: [CGPoint] = []
        for punto in candidatos {
            // El segundo toque, lejos del primero: otra zona de la pantalla.
            if let anterior = intentados.last, Self.distancia(punto, anterior) < pantalla.height / 4 { continue }
            intentados.append(punto)
            coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: punto.x - pantalla.minX, dy: punto.y - pantalla.minY))
                .tap()
            if elemento.waitForNonExistence(timeout: 3) { return true }
            if intentados.count == 2 { break }
        }
        XCTFail(
            "El globo no se cierra al tocar fuera (puntos probados: \(intentados), libres: \(candidatos.count)). \(diagnostico())",
            file: file, line: line)
        return false
    }

    /// El marco del globo: el del elemento `popover` que lo contiene si lo hay y es mayor que su
    /// botón; si no, el del botón, ensanchado por si el globo trae título y mensaje.
    @MainActor
    private func marcoDelGlobo(dentroDe elemento: XCUIElement) -> CGRect {
        let boton = elemento.frame
        let ensanchado = boton.insetBy(dx: -60, dy: -160)
        let globo = popovers.firstMatch
        // Si el «popover» es casi toda la pantalla no es el globo, sino el velo que hay detrás.
        let pantalla = frame
        guard globo.exists, globo.frame.contains(CGPoint(x: boton.midX, y: boton.midY)),
              globo.frame.width * globo.frame.height < pantalla.width * pantalla.height * 0.6
        else { return ensanchado }
        return globo.frame.union(boton).insetBy(dx: -24, dy: -24)
    }

    /// Lo que no se toca para cerrar un globo: el teclado con su barra de sugerencias (y la barra
    /// de «Listo» de los teclados numéricos) y todas las barras.
    @MainActor
    private func zonasProhibidas() -> [CGRect] {
        var zonas: [CGRect] = []
        let teclado = keyboards.firstMatch
        if teclado.exists {
            // Las sugerencias y «Listo» quedan encima del marco del teclado.
            zonas.append(teclado.frame.insetBy(dx: 0, dy: -110))
        }
        let barras = navigationBars.allElementsBoundByIndex.map(\.frame)
            + toolbars.allElementsBoundByIndex.map(\.frame)
            + tabBars.allElementsBoundByIndex.map(\.frame)
        zonas += barras.map { $0.insetBy(dx: 0, dy: -8) }
        return zonas
    }

    /// Puntos de los bordes izquierdo y derecho de la pantalla (donde no hay filas ni botones), a
    /// distintas alturas, que no están en ninguna zona prohibida ni junto al globo; los más
    /// alejados del globo, primero.
    private static func puntosLibres(pantalla: CGRect, prohibidos: [CGRect], globo: CGRect) -> [CGPoint] {
        guard pantalla.width > 0, pantalla.height > 0 else { return [] }
        let centro = CGPoint(x: globo.midX, y: globo.midY)
        var puntos: [CGPoint] = []
        for fraccionY in stride(from: 0.14, through: 0.90, by: 0.04) {
            for fraccionX in [0.03, 0.97] {
                let punto = CGPoint(
                    x: pantalla.minX + pantalla.width * fraccionX, y: pantalla.minY + pantalla.height * fraccionY)
                if globo.contains(punto) || prohibidos.contains(where: { $0.contains(punto) }) { continue }
                puntos.append(punto)
            }
        }
        return puntos.sorted { distancia($0, centro) > distancia($1, centro) }
    }

    private static func distancia(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    private static func marcosParecidos(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.midX - b.midX) < 2 && abs(a.midY - b.midY) < 2
    }
}
