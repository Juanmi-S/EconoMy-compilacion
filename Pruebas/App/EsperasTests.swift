import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Una puerta que deja esperando a quien llega hasta que se abre: así las pruebas deciden qué
/// pasa «durante la espera» de la IA o de la red.
actor Compuerta {
    private var abierta: Bool
    private var esperando: [CheckedContinuation<Void, Never>] = []
    private(set) var llegadas = 0

    init(abierta: Bool = false) {
        self.abierta = abierta
    }

    func pasar() async {
        llegadas += 1
        guard !abierta else { return }
        await withCheckedContinuation { esperando.append($0) }
    }

    func abrir() {
        abierta = true
        for continuacion in esperando { continuacion.resume() }
        esperando = []
    }
}

/// Una IA de mentira que tarda en sugerir la categoría hasta que se le abre la puerta.
struct IALenta: ServicioIA {
    let compuerta: Compuerta
    let respuesta: String

    var disponible: Bool { true }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? {
        await compuerta.pasar()
        return respuesta
    }

    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? { nil }
    func leerTicket(_ texto: String) async -> Ticket? { nil }
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? { nil }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}

/// Paso 4.4: tras cada espera (la IA, la red), el dato se vuelve a buscar. Lo que el usuario
/// haya hecho entretanto manda, y un borrado durante la espera no cierra la app.
@MainActor
@Suite("Tras cada espera se vuelve a comprobar el dato", .serialized)
struct EsperasTests {
    private let dia = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now
    private let categorias = Categoria.iniciales()

    private func categoria(_ nombre: String) throws -> UUID {
        try #require(categorias.first { $0.nombre == nombre }).id
    }

    /// Un almacén con las categorías de serie y un pago por revisar sin categoría.
    private func almacenConUnPago() throws -> (contexto: ModelContext, pago: UUID) {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        let pago = Movimiento(fecha: dia, importe: -9, comercio: "Bar Central", origen: .applePay, estado: .porRevisar)
        contexto.insert(MovimientoGuardado(pago))
        try contexto.save()
        return (contexto, pago.id)
    }

    private func esperarLlegada(_ compuerta: Compuerta) async throws {
        for _ in 0..<300 {
            if await compuerta.llegadas > 0 { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("La espera no ha llegado a empezar")
    }

    private func pagos(_ contexto: ModelContext) throws -> [MovimientoGuardado] {
        try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
    }

    // MARK: Categorizador

    @Test("Sin nada que cambie durante la espera, la sugerencia de la IA se aplica")
    func sugerenciaNormal() async throws {
        let (contexto, _) = try almacenConUnPago()
        let ia = IALenta(compuerta: Compuerta(abierta: true), respuesta: "Restaurantes")
        await Categorizador.categorizarPendientes(contexto: contexto, ia: ia)

        let restaurantes = try categoria("Restaurantes")
        let pago = try #require(try pagos(contexto).first)
        #expect(pago.categoriaID == restaurantes)
        #expect(pago.origenCategoria == .ia)
        #expect(!contexto.hasChanges)
    }

    @Test("Si la IA no responde a tiempo, el vencimiento queda anotado y ningún tiempo normal")
    func vencimientoSinTiempo() async throws {
        let (contexto, _) = try almacenConUnPago()
        let compuerta = Compuerta()
        let ia = IALenta(compuerta: compuerta, respuesta: "Restaurantes")
        let registro = Diagnostico(archivo: nil)
        let resultado = await Categorizador.categorizar(
            comercio: "Bar Central", importe: 9, contexto: contexto, ia: ia, limite: 0.1, registro: registro)
        await compuerta.abrir()
        #expect(resultado == nil)
        #expect(registro.registro.tiempos(de: .sugerirCategoria) == nil)
    }

    @Test("La categoría puesta a mano durante la espera no se pisa")
    func categoriaAMano() async throws {
        let (contexto, _) = try almacenConUnPago()
        let compuerta = Compuerta()
        let ia = IALenta(compuerta: compuerta, respuesta: "Restaurantes")
        let tarea = Task { @MainActor in await Categorizador.categorizarPendientes(contexto: contexto, ia: ia) }
        try await esperarLlegada(compuerta)

        // Mientras la IA piensa, el usuario le pone «Compras».
        let compras = try categoria("Compras")
        let pago = try #require(try pagos(contexto).first)
        pago.categoriaID = compras
        pago.origenCategoria = .usuario
        contexto.guardar()

        await compuerta.abrir()
        await tarea.value
        let despues = try #require(try pagos(contexto).first)
        #expect(despues.categoriaID == compras)
        #expect(despues.origenCategoria == .usuario)
    }

    @Test("Borrar la transacción durante la espera no cierra la app")
    func borradoDuranteLaEspera() async throws {
        let (contexto, id) = try almacenConUnPago()
        let compuerta = Compuerta()
        let ia = IALenta(compuerta: compuerta, respuesta: "Restaurantes")
        let tarea = Task { @MainActor in await Categorizador.categorizarPendientes(contexto: contexto, ia: ia) }
        try await esperarLlegada(compuerta)

        #expect(Borrador.borrar(.movimiento(id), en: contexto) == nil)

        await compuerta.abrir()
        await tarea.value
        #expect(try pagos(contexto).isEmpty)
        #expect(!contexto.hasChanges)
    }

    @Test("Si la categoría sugerida se borra durante la espera, el pago se queda sin categoría")
    func categoriaBorradaDuranteLaEspera() async throws {
        let (contexto, _) = try almacenConUnPago()
        let compuerta = Compuerta()
        let ia = IALenta(compuerta: compuerta, respuesta: "Restaurantes")
        let tarea = Task { @MainActor in await Categorizador.categorizarPendientes(contexto: contexto, ia: ia) }
        try await esperarLlegada(compuerta)

        let restaurantes = try categoria("Restaurantes")
        #expect(Borrador.borrar(.categoria(restaurantes, pasarA: nil), en: contexto) == nil)

        await compuerta.abrir()
        await tarea.value
        let pago = try #require(try pagos(contexto).first)
        #expect(pago.categoriaID == nil)
        let datos = try Copias.crear(contexto: contexto)
        #expect(Borrados.huerfanos(en: datos).isEmpty)
    }

    // MARK: Precios

    /// Una respuesta con la forma de las de Yahoo Finance y cifras inventadas: tres días hasta hoy.
    private func grafica(simbolo: String) -> Data {
        let ahora = Int(Date.now.timeIntervalSince1970)
        let marcas = [ahora - 172_800, ahora - 86_400, ahora].map(String.init).joined(separator: ",")
        let json = """
        {"chart":{"result":[{"meta":{"currency":"EUR","symbol":"\(simbolo)","exchangeName":"AMS","instrumentType":"ETF",\
        "regularMarketTime":\(ahora),"regularMarketPrice":130.52},\
        "timestamp":[\(marcas)],"indicators":{"quote":[{"close":[128.65,129.99,130.52]}]}}],"error":null}}
        """
        return Data(json.utf8)
    }

    /// Un almacén con un activo que ya tiene su cotización elegida, y la red de mentira puesta.
    private func almacenConUnActivo(_ compuerta: Compuerta) throws -> (contexto: ModelContext, activo: UUID) {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let activo = Activo(isin: "XX0000000001", ticker: "PRUEBA.AS", nombre: "Fondo de prueba", tipo: .etf)
        contexto.insert(ActivoGuardado(activo))
        try contexto.save()
        let respuesta = grafica(simbolo: "PRUEBA.AS")
        ServicioPrecios.descarga = { _ in
            await compuerta.pasar()
            return respuesta
        }
        return (contexto, activo.id)
    }

    private func actualizar(_ contexto: ModelContext) -> Task<ServicioPrecios.Resultado, Never> {
        Task { @MainActor in
            await ServicioPrecios.actualizar(contexto: contexto, forzar: true, aunqueDesactivados: true)
        }
    }

    @Test("Sin nada que cambie durante la espera, los precios se guardan")
    func preciosNormales() async throws {
        let original = ServicioPrecios.descarga
        defer { ServicioPrecios.descarga = original }
        let (contexto, activo) = try almacenConUnActivo(Compuerta(abierta: true))

        let resultado = await actualizar(contexto).value
        #expect(resultado == .hecho(actualizados: 1))
        let precios = try contexto.fetch(FetchDescriptor<PrecioGuardado>())
        #expect(!precios.isEmpty)
        #expect(precios.allSatisfy { $0.activoID == activo })
        #expect(!contexto.hasChanges)
    }

    @Test("Borrar el activo mientras llega su precio no cierra la app ni deja precios sueltos")
    func activoBorradoDuranteLaEspera() async throws {
        let original = ServicioPrecios.descarga
        defer { ServicioPrecios.descarga = original }
        let compuerta = Compuerta()
        let (contexto, activo) = try almacenConUnActivo(compuerta)
        let tarea = actualizar(contexto)
        try await esperarLlegada(compuerta)

        #expect(Borrador.borrar(.activo(activo), en: contexto) == nil)

        await compuerta.abrir()
        let resultado = await tarea.value
        #expect(resultado == .hecho(actualizados: 0))
        #expect(try contexto.fetchCount(FetchDescriptor<PrecioGuardado>()) == 0)
        #expect(try contexto.fetchCount(FetchDescriptor<ActivoGuardado>()) == 0)
    }

    @Test("Si el activo pasa a ser otro producto durante la espera, el precio que llega no es el suyo")
    func activoCambiadoDuranteLaEspera() async throws {
        let original = ServicioPrecios.descarga
        defer { ServicioPrecios.descarga = original }
        let compuerta = Compuerta()
        let (contexto, _) = try almacenConUnActivo(compuerta)
        let tarea = actualizar(contexto)
        try await esperarLlegada(compuerta)

        // El usuario corrige el ISIN: es otro producto y su cotización se olvida.
        let guardado = try #require(try contexto.fetch(FetchDescriptor<ActivoGuardado>()).first)
        ServicioPrecios.olvidarCotizacion(de: guardado)
        guardado.isin = "XX0000000002"
        contexto.guardar()

        await compuerta.abrir()
        let resultado = await tarea.value
        #expect(resultado == .hecho(actualizados: 0))
        #expect(try contexto.fetchCount(FetchDescriptor<PrecioGuardado>()) == 0)
        let despues = try #require(try contexto.fetch(FetchDescriptor<ActivoGuardado>()).first)
        #expect(despues.ticker.isEmpty)
    }
}
