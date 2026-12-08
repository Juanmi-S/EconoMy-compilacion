import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Una IA de mentira que acierta todos los comercios de la evaluación menos los que se le
/// dice que falle.
struct IAQueAcierta: ServicioIA {
    var fallando: Set<String> = []

    var disponible: Bool { true }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? {
        guard !fallando.contains(comercio) else { return "Otros" }
        return EvaluacionDeIA.casos.first { $0.comercio == comercio }?.esperada
    }

    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? { nil }
    func leerTicket(_ texto: String) async -> Ticket? { nil }
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? { nil }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}

/// Paso 4.8: Diagnóstico como lo define el TRD. La app deja registro de sus errores y de sus
/// tiempos, y en ese registro (y en el archivo que se exporta) no va ningún dato del usuario.
@MainActor
@Suite("El registro de diagnóstico de la app")
struct RegistroDeDiagnosticoTests {
    private let dia = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 10)) ?? .now

    /// Lo que no puede aparecer nunca en el registro: el comercio y el importe de la prueba.
    private let comercio = "Super La Plaza"
    private let prohibidos = ["Super La Plaza", "SUPER LA PLAZA", "4.321,09", "4321.09", "€"]

    /// Un error que lleva el comercio y el importe en su descripción, como podría llevarlos uno de verdad.
    private func errorConDatos(dominio: String, codigo: Int) -> NSError {
        let debajo = NSError(
            domain: "PruebaDeDebajo", code: 13,
            userInfo: [NSLocalizedDescriptionKey: "Fila de Super La Plaza por 4.321,09 €"])
        return NSError(
            domain: dominio, code: codigo,
            userInfo: [
                NSLocalizedDescriptionKey: "No se pudo guardar el pago de 4.321,09 € en Super La Plaza",
                NSUnderlyingErrorKey: debajo,
            ])
    }

    private func carpetaTemporal() throws -> URL {
        let carpeta = FileManager.default.temporaryDirectory
            .appending(path: "diagnostico-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        return carpeta
    }

    private func sinDatos(_ texto: String, _ donde: String) {
        for prohibido in prohibidos {
            #expect(!texto.contains(prohibido), "«\(prohibido)» aparece en \(donde)")
        }
    }

    // MARK: Errores

    @Test("Un guardado que falla queda en el registro con su código, sin importe ni comercio")
    func guardadoQueFalla() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let importe = try #require(Decimal(string: "-4321.09"))
        contexto.insert(MovimientoGuardado(Movimiento(fecha: dia, importe: importe, comercio: comercio, estado: .porRevisar)))
        let fallo = errorConDatos(dominio: "PruebaDelRegistroAlGuardar", codigo: 77)

        let guardado = contexto.guardar(con: { _ in throw fallo })
        ErroresDeGuardado.compartido.mensaje = nil
        #expect(!guardado)

        let registro = Diagnostico.compartido.registro
        let entrada = try #require(registro.entradas.last { $0.errores.first?.dominio == "PruebaDelRegistroAlGuardar" })
        #expect(entrada.operacion == .guardar)
        #expect(entrada.errores == [
            CodigoDeError(dominio: "PruebaDelRegistroAlGuardar", codigo: 77),
            CodigoDeError(dominio: "PruebaDeDebajo", codigo: 13),
        ])
        #expect(registro.errores.contains(entrada))
        sinDatos(RegistroDeDiagnostico.linea(entrada), "la línea del error")
        let texto = Diagnostico.compartido.texto()
        #expect(texto.contains("persistencia  guardar  error PruebaDelRegistroAlGuardar 77 < PruebaDeDebajo 13"))
        #expect(!texto.contains(comercio))
        #expect(!texto.contains("4.321,09"))
    }

    @Test("Una lectura que falla también queda en el registro")
    func lecturaQueFalla() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let fallo = errorConDatos(dominio: "PruebaDelRegistroAlLeer", codigo: 78)
        let leidos = contexto.leer(FetchDescriptor<MovimientoGuardado>(), con: { _, _ in throw fallo })
        ErroresDeGuardado.compartido.mensaje = nil
        #expect(leidos.isEmpty)

        let entrada = try #require(
            Diagnostico.compartido.registro.entradas.last { $0.errores.first?.dominio == "PruebaDelRegistroAlLeer" })
        #expect(entrada.operacion == .leer)
        #expect(entrada.errores.first?.codigo == 78)
    }

    @Test("De un error solo se guardan el dominio y el número, también de los que lleva debajo")
    func codigos() {
        let codigos = Diagnostico.codigos(de: errorConDatos(dominio: "Prueba", codigo: 5))
        #expect(codigos == [CodigoDeError(dominio: "Prueba", codigo: 5), CodigoDeError(dominio: "PruebaDeDebajo", codigo: 13)])
    }

    @Test("Una espera cancelada no cuenta como error")
    func cancelacion() {
        let registro = Diagnostico(archivo: nil)
        registro.error(.sugerirCategoria, CancellationError())
        #expect(registro.registro.entradas.isEmpty)
        registro.error(.sugerirCategoria, errorConDatos(dominio: "Prueba", codigo: 1))
        #expect(registro.registro.entradas.count == 1)
    }

    // MARK: Archivo

    @Test("El registro se guarda en su archivo y sigue ahí al volver a abrirlo, sin importe ni comercio")
    func archivo() throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let archivo = carpeta.appending(path: "dentro", directoryHint: .isDirectory).appending(path: "registro.json")

        let registro = Diagnostico(archivo: archivo)
        registro.error(.guardar, errorConDatos(dominio: "Prueba", codigo: 77))
        registro.tiempo(.arranque, segundos: 0.82)

        let enDisco = try #require(String(data: try Data(contentsOf: archivo), encoding: .utf8))
        sinDatos(enDisco, "el archivo del registro")

        let reabierto = Diagnostico(archivo: archivo)
        #expect(reabierto.registro == registro.registro)
        #expect(reabierto.registro.entradas.map(\.operacion) == [.guardar, .arranque])

        reabierto.vaciar()
        #expect(Diagnostico(archivo: archivo).registro.entradas.isEmpty)
    }

    @Test("El archivo exportado lleva la versión, los tiempos y los errores, y ningún importe ni comercio")
    func exportado() throws {
        let carpeta = try carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let registro = Diagnostico(archivo: nil)
        registro.error(.guardar, errorConDatos(dominio: "Prueba", codigo: 77))
        registro.tiempo(.atajoApplePay, segundos: 3.2)

        let destino = try #require(registro.exportar(a: carpeta))
        #expect(destino.lastPathComponent == "EconoMy-diagnostico.txt")
        let texto = try #require(String(data: try Data(contentsOf: destino), encoding: .utf8))
        #expect(texto.contains("Versión: \(Diagnostico.version)"))
        #expect(texto.contains("Sistema: iOS "))
        #expect(texto.contains("- Atajo de Apple Pay: último 3,20 s"))
        #expect(texto.contains("Errores: 1"))
        #expect(texto.contains("persistencia  guardar  error Prueba 77 < PruebaDeDebajo 13"))
        sinDatos(texto, "el archivo exportado")
    }

    @Test("Varias anotaciones a la vez desde distintos hilos no se pisan")
    func aLaVez() async {
        let registro = Diagnostico(archivo: nil)
        await withTaskGroup(of: Void.self) { grupo in
            for numero in 0..<60 {
                grupo.addTask { registro.tiempo(.sugerirCategoria, segundos: Double(numero)) }
            }
        }
        #expect(registro.registro.entradas.count == 60)
        #expect(Set(registro.registro.entradas.compactMap(\.segundos)).count == 60)
    }

    // MARK: Tiempos

    @Test("El Atajo de Apple Pay deja lo que ha tardado, sin el importe ni el comercio del pago")
    func atajo() async throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let registro = Diagnostico(archivo: nil)

        let dicho = try await RegistrarPagoIntent.registrar(
            importe: "4.321,09 €", comercio: "SUPER LA PLAZA", tarjeta: nil,
            contexto: contexto, ia: IAQueAcierta(), registro: registro)

        #expect(dicho.hasPrefix("Apuntado: "))
        #expect(try contexto.fetchCount(FetchDescriptor<MovimientoGuardado>()) == 1)
        let entradas = registro.registro.entradas
        #expect(entradas.map(\.operacion) == [.sugerirCategoria, .atajoApplePay])
        #expect(entradas.allSatisfy { !$0.esError && ($0.segundos ?? -1) >= 0 })
        #expect(registro.registro.tiempos(de: .atajoApplePay)?.medidas == 1)
        sinDatos(registro.texto(), "el registro tras el Atajo")
    }

    @Test("Cada sugerencia de categoría de la IA deja su tiempo; la que sale de una regla, no")
    func sugerencia() async throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let categorias = Categoria.iniciales()
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        let restaurantes = try #require(categorias.first { $0.nombre == "Restaurantes" })
        contexto.insert(ReglaGuardada(Regla.nueva(para: "Bar Central", categoriaID: restaurantes.id)))
        try contexto.save()
        let registro = Diagnostico(archivo: nil)

        let porRegla = await Categorizador.categorizar(
            comercio: "Bar Central", importe: 9, contexto: contexto, ia: IAQueAcierta(), limite: 3, registro: registro)
        #expect(porRegla?.1 == .regla)
        #expect(registro.registro.entradas.isEmpty)

        let porIA = await Categorizador.categorizar(
            comercio: "PANADERIA LA ESPIGA", importe: 3, contexto: contexto, ia: IAQueAcierta(), limite: 3,
            registro: registro)
        #expect(porIA?.1 == .ia)
        #expect(registro.registro.tiempos(de: .sugerirCategoria)?.medidas == 1)
    }

    @Test("El arranque solo se mide cuando tiene sentido")
    func arranque() throws {
        let ahora = Date.now
        let hace = { (segundos: Double) in ahora.addingTimeInterval(-segundos) }
        #expect(Arranque.segundos(inicio: hace(0.8), primeraPantalla: ahora, preparadaDeAntemano: false, sinPantalla: false)
            .map { abs($0 - 0.8) < 0.001 } == true)
        // iOS preparó la app de antemano, o la lanzó el Atajo sin pantalla: no es un arranque.
        #expect(Arranque.segundos(inicio: hace(0.8), primeraPantalla: ahora, preparadaDeAntemano: true, sinPantalla: false) == nil)
        #expect(Arranque.segundos(inicio: hace(0.8), primeraPantalla: ahora, preparadaDeAntemano: false, sinPantalla: true) == nil)
        // Cifras sin sentido: sin dato, en el futuro o de hace demasiado.
        #expect(Arranque.segundos(inicio: nil, primeraPantalla: ahora, preparadaDeAntemano: false, sinPantalla: false) == nil)
        #expect(Arranque.segundos(inicio: hace(-5), primeraPantalla: ahora, preparadaDeAntemano: false, sinPantalla: false) == nil)
        #expect(Arranque.segundos(inicio: hace(3600), primeraPantalla: ahora, preparadaDeAntemano: false, sinPantalla: false) == nil)

        // El sistema dice cuándo empezó este proceso: antes de ahora y no hace días.
        let inicio = try #require(Arranque.inicioDelProceso())
        #expect(inicio < ahora)
        #expect(ahora.timeIntervalSince(inicio) < 86_400)
    }

    // MARK: Evaluación de la IA

    @Test("La evaluación pasa los 100 comercios, cuenta los aciertos y lo deja en el registro")
    func evaluacion() async {
        let registro = Diagnostico(archivo: nil)
        let fallando = Set(EvaluacionDeIA.casos.prefix(10).map(\.comercio))
        var avances: [Int] = []

        let resultado = await EvaluadorDeIA.evaluar(ia: IAQueAcierta(fallando: fallando), registro: registro) {
            avances.append($0)
        }

        #expect(resultado.total == 100)
        #expect(resultado.aciertos == 90)
        #expect(resultado.porcentaje == 90)
        #expect(resultado.cumpleElAcierto)
        #expect(resultado.fallos.count == 10)
        #expect(avances == Array(1...100))
        let entrada = registro.registro.entradas.last
        #expect(entrada?.operacion == .evaluacionDeIA)
        #expect(entrada?.cuenta == 90)
        #expect(registro.registro.entradas.count == 1)
    }

    @Test("Una evaluación que se para a medias no deja nada en el registro")
    func evaluacionParada() async throws {
        let registro = Diagnostico(archivo: nil)
        let compuerta = Compuerta()
        let ia = IALenta(compuerta: compuerta, respuesta: "Supermercado")
        let tarea = Task { @MainActor in await EvaluadorDeIA.evaluar(ia: ia, registro: registro) }
        for _ in 0..<300 {
            if await compuerta.llegadas > 0 { break }
            try await Task.sleep(for: .milliseconds(10))
        }

        tarea.cancel()
        await compuerta.abrir()
        let resultado = await tarea.value
        #expect(resultado.total < 100)
        #expect(registro.registro.entradas.isEmpty)
    }

    // MARK: Pantalla

    @Test("La pantalla dice si cada tiempo está dentro de su objetivo")
    func textosDeLaPantalla() {
        #expect(PantallaDiagnostico.detalle(de: nil, objetivo: 1) == "Objetivo: menos de 1 s.")
        #expect(PantallaDiagnostico.detalle(de: nil, objetivo: nil).isEmpty)
        let bien = ResumenDeTiempos(ultimo: 0.8, mediana: 0.79, maximo: 1.1, medidas: 12)
        #expect(PantallaDiagnostico.detalle(de: bien, objetivo: 1)
            == "Dentro del objetivo (menos de 1 s). Mediana 0,79 s, máximo 1,10 s, 12 medidas.")
        let mal = ResumenDeTiempos(ultimo: 6, mediana: 6, maximo: 6, medidas: 1)
        #expect(PantallaDiagnostico.detalle(de: mal, objetivo: 5)
            == "Por encima del objetivo (menos de 5 s). Mediana 6,00 s, máximo 6,00 s, 1 medida.")
        #expect(PantallaDiagnostico.veredicto(true, objetivo: "al menos un 85 %") == "Cumple el objetivo: al menos un 85 %.")
        #expect(PantallaDiagnostico.veredicto(false, objetivo: "menos de 2 s") == "No llega al objetivo: menos de 2 s.")
        #expect(PantallaDiagnostico.explicacionDelRegistro.contains("No lleva importes, comercios ni ningún otro dato tuyo"))
    }
}
