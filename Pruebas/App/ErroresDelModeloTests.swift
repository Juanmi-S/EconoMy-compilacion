import EconoMyCore
import Foundation
import FoundationModels
import Testing
@testable import EconoMy

/// Un modelo que tarda mucho en interpretar una pregunta (la espera se corta al cancelarla).
struct IADeConsultaQueTarda: ServicioIA {
    var disponible: Bool { true }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? { nil }
    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? { nil }
    func leerTicket(_ texto: String) async -> Ticket? { nil }
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? {
        try? await Task.sleep(for: .seconds(5))
        return Consulta(tipo: .gasto)
    }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}

/// Un modelo que interpreta cualquier pregunta como un gasto, al instante.
struct IADeConsultaQueEntiende: ServicioIA {
    var disponible: Bool { true }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? { nil }
    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? { nil }
    func leerTicket(_ texto: String) async -> Ticket? { nil }
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? {
        Consulta(tipo: .gasto)
    }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}

/// Paso 7.1: un error del modelo acababa en «no te he entendido» y no se sabía si había sido el
/// filtro, el contexto o el idioma. Ahora queda en Diagnóstico con el nombre de su tipo, y con
/// nada de lo que el error lleva dentro.
@MainActor
@Suite("Errores del modelo en Diagnóstico")
struct ErroresDelModeloTests {
    private enum ErrorDePrueba: Error {
        case sinDatos
        case conDatos(String)
    }

    /// Un error que se describe a sí mismo: su descripción podría decir cualquier cosa.
    private enum ErrorQueHabla: Error, CustomStringConvertible {
        case uno
        var description: String { "45 € en Super La Plaza" }
    }

    private let secreto = "45 € en Super La Plaza"

    @Test("Un error del modelo queda en Diagnóstico con su tipo, sin nada de lo que lleva dentro")
    func errorDelModelo() throws {
        let error = LanguageModelSession.GenerationError.guardrailViolation(.init(debugDescription: secreto))
        let registro = Diagnostico(archivo: nil)
        registro.error(.interpretarConsulta, error)

        let entrada = try #require(registro.registro.errores.first)
        #expect(entrada.operacion == .interpretarConsulta)
        let codigo = try #require(entrada.errores.first)
        #expect(codigo.tipo == "guardrailViolation")
        #expect(codigo.dominio.contains("GenerationError"))

        // Ni en el archivo ni en el texto que se exporta viaja lo de dentro.
        let json = try #require(String(data: try registro.registro.codificado(), encoding: .utf8))
        let texto = registro.registro.texto(version: "v", sistema: "s", generado: .now)
        #expect(texto.contains("(guardrailViolation)"))
        for prohibido in ["Super La Plaza", "45 €", "Plaza"] {
            #expect(!json.contains(prohibido))
            #expect(!texto.contains(prohibido))
        }
    }

    @Test("Cada fallo del modelo se distingue por su nombre: el contexto, el idioma, el filtro")
    func cadaFallo() {
        let contexto = LanguageModelSession.GenerationError.Context(debugDescription: secreto)
        #expect(Diagnostico.caso(de: LanguageModelSession.GenerationError.exceededContextWindowSize(contexto)) == "exceededContextWindowSize")
        #expect(Diagnostico.caso(de: LanguageModelSession.GenerationError.unsupportedLanguageOrLocale(contexto)) == "unsupportedLanguageOrLocale")
        #expect(Diagnostico.caso(de: LanguageModelSession.GenerationError.guardrailViolation(contexto)) == "guardrailViolation")
    }

    @Test("Del error solo sale el nombre del caso; si no hay un nombre seguro, nada")
    func soloElNombre() {
        #expect(Diagnostico.caso(de: ErrorDePrueba.sinDatos) == "sinDatos")
        #expect(Diagnostico.caso(de: ErrorDePrueba.conDatos(secreto)) == "conDatos")
        // Un error que se describe a sí mismo no se usa: su descripción no es un nombre.
        #expect(Diagnostico.caso(de: ErrorQueHabla.uno) == nil)
        // Los errores de Cocoa no son enumeraciones: se quedan con su dominio y su número.
        #expect(Diagnostico.caso(de: NSError(domain: "Prueba", code: 5)) == nil)
        #expect(Diagnostico.caso(de: CocoaError(.fileNoSuchFile)) == nil)

        let codigos = Diagnostico.codigos(de: ErrorDePrueba.conDatos(secreto))
        #expect(codigos.first?.tipo == "conDatos")
        #expect(codigos.first?.texto.contains("Plaza") == false)
    }

    // MARK: Tiempo agotado y respuesta no válida

    /// Una pregunta que las reglas no entienden (lo comprueba EmyTests en el núcleo): así llega al modelo.
    private let preguntaSecreta = "¿Qué tiempo hace mañana?"

    private func datosVacios() -> DatosEmy {
        DatosEmy(cuentas: [], movimientos: [], categorias: Categoria.iniciales())
    }

    @Test("Si vence el límite de Emy, queda «tiempo agotado» sin nada de la pregunta")
    func tiempoAgotadoDeEmy() async throws {
        let registro = Diagnostico(archivo: nil)
        let consulta = await ServicioEmy.interpretar(
            preguntaSecreta, datos: datosVacios(), anterior: nil, ia: IADeConsultaQueTarda(), limite: 0.05, registro: registro)

        #expect(consulta.tipo == .desconocida)
        let entradas = registro.registro.entradas
        #expect(entradas.count == 1)
        let entrada = try #require(entradas.first)
        #expect(entrada.operacion == .interpretarConsulta)
        #expect(entrada.errores.first?.tipo == "tiempoAgotado")
        #expect((entrada.segundos ?? 0) >= 0.05)

        let json = try #require(String(data: try registro.registro.codificado(), encoding: .utf8))
        let texto = registro.registro.texto(version: "v", sistema: "s", generado: .now)
        for prohibido in ["tiempo hace", "mañana"] {
            #expect(!json.contains(prohibido))
            #expect(!texto.contains(prohibido))
        }
    }

    @Test("Un modelo que responde a tiempo, o que no entiende, no deja ninguna línea")
    func sinLineaSiNoVence() async {
        let registro = Diagnostico(archivo: nil)
        let bien = await ServicioEmy.interpretar(
            preguntaSecreta, datos: datosVacios(), anterior: nil, ia: IADeConsultaQueEntiende(), limite: 5, registro: registro)
        #expect(bien.tipo == .gasto)

        // Que el modelo diga «no lo sé» (nil) no es un vencimiento.
        _ = await ServicioEmy.interpretar(
            preguntaSecreta, datos: datosVacios(), anterior: nil, ia: IAQueNoEntiende(), limite: 5, registro: registro)
        #expect(registro.registro.entradas.isEmpty)
    }

    @Test("Cada operación con límite anota el vencimiento con su nombre, una sola vez")
    func conLimiteAnota() async {
        let registro = Diagnostico(archivo: nil)
        let nada: Int? = await conLimite(segundos: 0.05, operacion: .interpretarApunte, registro: registro) {
            try? await Task.sleep(for: .seconds(5))
            return 1
        }
        #expect(nada == nil)
        #expect(registro.registro.entradas.map(\.operacion) == [.interpretarApunte])

        // Sin operación (la evaluación de la IA) no se anota nada; y a tiempo, tampoco.
        let sinNombre: Int? = await conLimite(segundos: 0.05, registro: registro) {
            try? await Task.sleep(for: .seconds(5))
            return 1
        }
        let atiempo: Int? = await conLimite(segundos: 5, operacion: .leerTicketConIA, registro: registro) { 7 }
        #expect(sinNombre == nil)
        #expect(atiempo == 7)
        #expect(registro.registro.entradas.count == 1)
    }

    @Test("Un tipo de consulta desconocido queda como «respuesta no válida» con el campo, no el valor")
    func tipoDesconocido() throws {
        let registro = Diagnostico(archivo: nil)
        #expect(ServicioEmy.tipoValido("gasto", registro: registro) == .gasto)
        #expect(registro.registro.entradas.isEmpty)

        #expect(ServicioEmy.tipoValido("inventadoSecreto", registro: registro) == nil)
        let entrada = try #require(registro.registro.entradas.first)
        #expect(registro.registro.entradas.count == 1)
        #expect(entrada.operacion == .interpretarConsulta)
        #expect(entrada.errores.first?.tipo == "respuestaNoValida_tipo")
        let json = try #require(String(data: try registro.registro.codificado(), encoding: .utf8))
        #expect(!json.contains("inventadoSecreto"))
    }

    @Test("Un campo fuera de la lista se descarta y se anota por su nombre; «ninguna» es normal")
    func campoDescartado() throws {
        let registro = Diagnostico(archivo: nil)
        let lista = ["Ocio", "Hogar"]
        #expect(ServicioEmy.valorElegido("Ocio", de: lista, campo: "categoria", registro: registro) == "Ocio")
        #expect(ServicioEmy.valorElegido("ninguna", de: lista, campo: "categoria", registro: registro) == nil)
        #expect(ServicioEmy.valorElegido("ninguno", de: lista, campo: "comercio", registro: registro) == nil)
        #expect(ServicioEmy.valorElegido(nil, de: lista, campo: "categoria", registro: registro) == nil)
        #expect(registro.registro.entradas.isEmpty)

        #expect(ServicioEmy.valorElegido("CategoriaInventada", de: lista, campo: "categoria", registro: registro) == nil)
        let entrada = try #require(registro.registro.entradas.first)
        #expect(entrada.errores.first?.tipo == "respuestaNoValida_categoria")
        let json = try #require(String(data: try registro.registro.codificado(), encoding: .utf8))
        #expect(!json.contains("CategoriaInventada"))
    }

    @Test("Diagnóstico cuenta con palabras el tiempo agotado y la respuesta no válida")
    func textosDeDiagnostico() {
        let registro = Diagnostico(archivo: nil)
        registro.tiempoAgotado(.interpretarConsulta, segundos: 6)
        registro.respuestaNoValida(.interpretarConsulta, campo: "tipo")
        registro.error(.guardar, ErrorDePrueba.sinDatos)
        let entradas = registro.registro.entradas

        #expect(Diagnostico.descripcion(de: entradas[0]) == "Apple Intelligence no ha respondido a tiempo (6,00 s).")
        #expect(Diagnostico.descripcion(de: entradas[1]) == "Apple Intelligence ha dado una respuesta no válida en el campo «tipo».")
        // Un error de verdad se sigue enseñando con su dominio, su número y su nombre.
        #expect(Diagnostico.descripcion(de: entradas[2]) == entradas[2].errores.map(\.texto).joined(separator: "\n"))
        // Las dos líneas nuevas cuentan como errores: salen en «Últimos errores».
        #expect(registro.registro.errores.count == 3)
    }

    @Test("Antes de borrar la conversación con Emy se dice qué se borra y qué no")
    func avisoAlEmpezar() {
        #expect(VistaEmy.avisoAlEmpezar == "Se borra esta conversación. Lo que le has enseñado a Emy se queda.")
    }
}
