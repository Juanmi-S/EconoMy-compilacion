import Foundation

/// Las áreas de la app que dejan registro (TRD, Rendimiento y observabilidad).
public enum AreaDeDiagnostico: String, Codable, CaseIterable, Sendable {
    case app
    case persistencia
    case ia
    case intents
    case importacion
    case red
}

/// Qué estaba haciendo la app cuando midió un tiempo o se encontró con un error. Es una lista
/// cerrada a propósito: en el registro no cabe ningún texto libre.
public enum OperacionDiagnosticada: String, Codable, CaseIterable, Sendable {
    case arranque
    case abrirAlmacen
    case guardar
    case leer
    case copiaDeSeguridad
    case restaurarCopia
    case sugerirCategoria
    case interpretarApunte
    case leerTicketConIA
    case interpretarConsulta
    case redactarResumen
    case evaluacionDeIA
    case atajoApplePay
    case importarExtracto
    case importarTicket
    case precios
    case proteger
    case avisos

    public var area: AreaDeDiagnostico {
        switch self {
        case .arranque, .avisos: .app
        case .abrirAlmacen, .guardar, .leer, .copiaDeSeguridad, .restaurarCopia, .proteger: .persistencia
        case .sugerirCategoria, .interpretarApunte, .leerTicketConIA, .interpretarConsulta, .redactarResumen,
             .evaluacionDeIA: .ia
        case .atajoApplePay: .intents
        case .importarExtracto, .importarTicket: .importacion
        case .precios: .red
        }
    }

    /// Cómo se llama en la pantalla de diagnóstico.
    public var nombre: String {
        switch self {
        case .arranque: "Arranque"
        case .abrirAlmacen: "Abrir los datos"
        case .guardar: "Guardar"
        case .leer: "Leer"
        case .copiaDeSeguridad: "Copia de seguridad"
        case .restaurarCopia: "Restaurar una copia"
        case .sugerirCategoria: "Sugerencia de categoría"
        case .interpretarApunte: "Apunte por texto"
        case .leerTicketConIA: "Leer un ticket con Apple Intelligence"
        case .interpretarConsulta: "Pregunta a Emy"
        case .redactarResumen: "Resumen del mes"
        case .evaluacionDeIA: "Evaluación de Apple Intelligence"
        case .atajoApplePay: "Atajo de Apple Pay"
        case .importarExtracto: "Importar un extracto"
        case .importarTicket: "Importar un ticket"
        case .precios: "Precios de inversiones"
        case .proteger: "Proteger los archivos"
        case .avisos: "Avisos"
        }
    }

    /// El tiempo que el TRD pide no superar, en segundos, donde lo pide.
    public var objetivoEnSegundos: Double? {
        switch self {
        case .arranque: 1
        case .sugerirCategoria: 2
        case .atajoApplePay: 5
        default: nil
        }
    }
}

/// El dominio y el número de un error y, si lo tiene, el nombre de su tipo. Nada más: ni su
/// descripción ni lo que lleve dentro, que es donde podría viajar un dato del usuario.
public struct CodigoDeError: Codable, Equatable, Hashable, Sendable {
    public let dominio: String
    public let codigo: Int
    /// El nombre del caso, si el error es una enumeración («guardrailViolation»,
    /// «exceededContextWindowSize»): dice qué ha fallado (el filtro, el contexto, el idioma) sin
    /// llevar nada de lo que el error tenga dentro. Es un identificador del código, no un texto.
    public let tipo: String?

    public init(dominio: String, codigo: Int, tipo: String? = nil) {
        self.dominio = Self.limpio(dominio)
        self.codigo = codigo
        self.tipo = tipo.flatMap(Self.identificador)
    }

    public init(from decoder: any Decoder) throws {
        let contenedor = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            dominio: try contenedor.decode(String.self, forKey: .dominio),
            codigo: try contenedor.decode(Int.self, forKey: .codigo),
            tipo: try contenedor.decodeIfPresent(String.self, forKey: .tipo))
    }

    public var texto: String {
        tipo.map { "\(dominio) \(codigo) (\($0))" } ?? "\(dominio) \(codigo)"
    }

    /// Un nombre de caso es un identificador: letras sin tilde, cifras y guion bajo, empieza por
    /// letra y es corto. Lo que no sea eso no se guarda, por si alguien pasara una frase.
    static func identificador(_ texto: String) -> String? {
        let letras = ("a"..."z") as ClosedRange<Character>
        let mayusculas = ("A"..."Z") as ClosedRange<Character>
        let cifras = ("0"..."9") as ClosedRange<Character>
        guard let primera = texto.first, letras.contains(primera) || mayusculas.contains(primera),
              texto.count <= 60,
              texto.allSatisfy({ letras.contains($0) || mayusculas.contains($0) || cifras.contains($0) || $0 == "_" })
        else { return nil }
        return texto
    }

    /// Un dominio es el nombre de un tipo o de una librería («NSCocoaErrorDomain»,
    /// «SwiftData.SwiftDataError»): letras, cifras, puntos y guiones, y no muy largo. Lo que no
    /// sea eso se quita, por si alguien metiera una frase donde va un nombre.
    static func limpio(_ dominio: String) -> String {
        let permitido = dominio.unicodeScalars.filter { escalar in
            CharacterSet.alphanumerics.contains(escalar) || escalar == "." || escalar == "_" || escalar == "-"
        }
        return String(String(String.UnicodeScalarView(permitido)).prefix(80))
    }
}

/// Una línea del registro: cuándo, qué operación y, según el caso, cuánto tardó, con qué
/// error terminó o cuántas cosas contó. No tiene ningún campo de texto libre: por construcción
/// no puede llevar un importe, un comercio ni ningún otro dato del usuario.
public struct EntradaDeDiagnostico: Codable, Equatable, Sendable {
    public let fecha: Date
    public let operacion: OperacionDiagnosticada
    /// Lo que tardó, si se midió.
    public let segundos: Double?
    /// Los errores encadenados, del de más arriba al de más abajo. Vacío si no hubo error.
    public let errores: [CodigoDeError]
    /// Una cuenta sin unidades de dinero: por ejemplo, los aciertos de la evaluación de la IA.
    public let cuenta: Int?

    public init(
        fecha: Date, operacion: OperacionDiagnosticada, segundos: Double? = nil, errores: [CodigoDeError] = [],
        cuenta: Int? = nil
    ) {
        self.fecha = fecha
        self.operacion = operacion
        self.segundos = segundos
        self.errores = Array(errores.prefix(6))
        self.cuenta = cuenta
    }

    public var esError: Bool { !errores.isEmpty }
}

/// Lo que se sabe de los tiempos medidos de una operación.
public struct ResumenDeTiempos: Equatable, Sendable {
    public let ultimo: Double
    public let mediana: Double
    public let maximo: Double
    public let medidas: Int

    public init(ultimo: Double, mediana: Double, maximo: Double, medidas: Int) {
        self.ultimo = ultimo
        self.mediana = mediana
        self.maximo = maximo
        self.medidas = medidas
    }
}

/// El registro de diagnóstico de la app (TRD): errores y tiempos medidos, sin datos personales.
/// Sin un Mac, es la única forma de saber qué pasa en el iPhone.
public struct RegistroDeDiagnostico: Codable, Equatable, Sendable {
    /// Cuántas líneas se guardan como mucho; al pasar de ahí se van las más antiguas.
    public static let maximo = 400

    public private(set) var entradas: [EntradaDeDiagnostico]

    public init(entradas: [EntradaDeDiagnostico] = []) {
        self.entradas = Array(entradas.suffix(Self.maximo))
    }

    public mutating func anotar(_ entrada: EntradaDeDiagnostico) {
        entradas.append(entrada)
        if entradas.count > Self.maximo {
            entradas.removeFirst(entradas.count - Self.maximo)
        }
    }

    public mutating func vaciar() {
        entradas = []
    }

    /// Los errores, del más reciente al más antiguo.
    public var errores: [EntradaDeDiagnostico] {
        entradas.filter(\.esError).reversed()
    }

    /// Los tiempos medidos de una operación que terminó sin error; `nil` si no hay ninguno.
    public func tiempos(de operacion: OperacionDiagnosticada) -> ResumenDeTiempos? {
        let medidos = entradas.filter { $0.operacion == operacion && !$0.esError }.compactMap(\.segundos)
        guard let ultimo = medidos.last, let maximo = medidos.max() else { return nil }
        let ordenados = medidos.sorted()
        let mitad = ordenados.count / 2
        let mediana = ordenados.count.isMultiple(of: 2) ? (ordenados[mitad - 1] + ordenados[mitad]) / 2 : ordenados[mitad]
        return ResumenDeTiempos(ultimo: ultimo, mediana: mediana, maximo: maximo, medidas: medidos.count)
    }

    // MARK: Archivo

    public func codificado() throws -> Data {
        // Las fechas van como las guarda `Date`: así se leen exactamente iguales.
        try JSONEncoder().encode(self)
    }

    /// Lee un registro guardado. Si el archivo no se entiende (por ejemplo, es de otra versión
    /// de la app), se empieza uno nuevo: el registro nunca debe impedir nada.
    public static func leido(de datos: Data) -> RegistroDeDiagnostico {
        let leido = try? JSONDecoder().decode(RegistroDeDiagnostico.self, from: datos)
        return RegistroDeDiagnostico(entradas: leido?.entradas ?? [])
    }

    // MARK: Exportar

    /// Las operaciones cuyo tiempo se enseña y se exporta siempre, en este orden.
    public static let operacionesMedidas: [OperacionDiagnosticada] = [.arranque, .atajoApplePay, .sugerirCategoria]

    /// El registro como texto, para exportarlo a un archivo. `version` y `sistema` son los de
    /// la app y el iPhone («0.1.0 (1)», «iOS 26.1»).
    public func texto(version: String, sistema: String, generado: Date) -> String {
        var lineas = [
            "EconoMy · registro de diagnóstico",
            "Versión: \(version)",
            "Sistema: \(sistema)",
            "Generado: \(Self.marca(generado))",
            "No lleva importes, comercios ni ningún otro dato tuyo: solo qué operación fue, cuánto tardó y el "
                + "código del error.",
            "",
            "Tiempos medidos",
        ]
        for operacion in Self.operacionesMedidas {
            let objetivo = operacion.objetivoEnSegundos.map { " (objetivo: menos de \(Self.segundos($0)))" } ?? ""
            if let tiempos = tiempos(de: operacion) {
                lineas.append(
                    "- \(operacion.nombre): último \(Self.segundos(tiempos.ultimo)), mediana \(Self.segundos(tiempos.mediana)), "
                        + "máximo \(Self.segundos(tiempos.maximo)), \(tiempos.medidas) medidas\(objetivo)")
            } else {
                lineas.append("- \(operacion.nombre): sin medidas\(objetivo)")
            }
        }
        let errores = errores
        lineas += ["", "Errores: \(errores.count)"]
        lineas += errores.map(Self.linea)
        lineas += ["", "Todo el registro, de lo más antiguo a lo más reciente: \(entradas.count)"]
        lineas += entradas.map(Self.linea)
        return lineas.joined(separator: "\n") + "\n"
    }

    public static func linea(_ entrada: EntradaDeDiagnostico) -> String {
        var partes = [marca(entrada.fecha), entrada.operacion.area.rawValue, entrada.operacion.rawValue]
        if let segundos = entrada.segundos { partes.append(Self.segundos(segundos)) }
        if let cuenta = entrada.cuenta { partes.append("cuenta \(cuenta)") }
        if entrada.esError { partes.append("error " + entrada.errores.map(\.texto).joined(separator: " < ")) }
        return partes.joined(separator: "  ")
    }

    /// «2026-12-05 02:16:38Z», en hora universal.
    static func marca(_ fecha: Date) -> String {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let partes = calendario.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fecha)
        func dos(_ valor: Int?) -> String {
            let texto = String(valor ?? 0)
            return texto.count < 2 ? "0" + texto : texto
        }
        return "\(partes.year ?? 0)-\(dos(partes.month))-\(dos(partes.day)) "
            + "\(dos(partes.hour)):\(dos(partes.minute)):\(dos(partes.second))Z"
    }

    /// «0,84 s», con dos decimales y coma.
    public static func segundos(_ valor: Double) -> String {
        let centesimas = Int((max(valor, 0) * 100).rounded())
        let decimales = centesimas % 100
        return "\(centesimas / 100),\(decimales < 10 ? "0" : "")\(decimales) s"
    }
}
