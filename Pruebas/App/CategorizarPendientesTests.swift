import EconoMyCore
import Foundation
import SwiftData
import Synchronization
import Testing
@testable import EconoMy

/// Un modelo falso que apunta por qué comercios le preguntan y responde lo que se le diga.
final class IAQueCuenta: ServicioIA {
    private let preguntas = Mutex<[String]>([])
    private let respuestas: [String: String]
    private let porDefecto: String?

    /// `respuestas`: categoría por comercio (sin mayúsculas ni tildes). Para los demás, `porDefecto`.
    init(respuestas: [String: String] = [:], porDefecto: String? = nil) {
        self.respuestas = respuestas
        self.porDefecto = porDefecto
    }

    var disponible: Bool { true }

    /// Los comercios por los que se ha preguntado, en orden.
    var preguntados: [String] { preguntas.withLock { $0 } }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? {
        preguntas.withLock { $0.append(comercio) }
        // Una espera de verdad, para que otra llamada pueda colarse en medio como en la app.
        try? await Task.sleep(for: .milliseconds(5))
        return respuestas[PendientesDeCategoria.clave(comercio)] ?? porDefecto
    }

    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? { nil }
    func leerTicket(_ texto: String) async -> Ticket? { nil }
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? { nil }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}

/// Paso 6.4 (B9): importar varios años no puede lanzar miles de peticiones al modelo. Una por
/// comercio distinto, con tope por tanda, guardando cada pocas y una sola tanda a la vez.
@MainActor
@Suite("Categorizar lo pendiente")
struct CategorizarPendientesTests {
    private let contenedor = Almacen.crearContenedor(enMemoria: true)
    private let categorias = Categoria.iniciales()

    private var deGasto: [Categoria] { categorias.filter { !$0.esIngreso } }

    /// Un almacén con las categorías de serie y los gastos por revisar que se le digan:
    /// `cuantos` de cada comercio, sin categoría.
    private func baseDeDatos(_ pendientes: [(comercio: String, cuantos: Int)]) throws -> ModelContext {
        let contexto = ModelContext(contenedor)
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        var dia = 0
        for (comercio, cuantos) in pendientes {
            for numero in 0..<cuantos {
                dia += 1
                contexto.insert(MovimientoGuardado(Movimiento(
                    fecha: Date(timeIntervalSince1970: 1_790_000_000 + Double(dia) * 3600),
                    importe: Decimal(-(10 + numero)), conceptoOriginal: comercio.uppercased(), comercio: comercio,
                    origen: .importacion, estado: .porRevisar)))
            }
        }
        try contexto.save()
        return contexto
    }

    private func guardados(_ contexto: ModelContext) throws -> [MovimientoGuardado] {
        try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
    }

    private func sinCategoria(_ contexto: ModelContext) throws -> Int {
        try guardados(contexto).filter { $0.categoriaID == nil }.count
    }

    @Test("Una petición por comercio distinto, no una por transacción")
    func porComercio() async throws {
        let contexto = try baseDeDatos([("Super La Plaza", 25), ("Gimnasio Centro", 10), ("Cafetería Sol", 4), ("Quiosco", 1)])
        let comida = try #require(deGasto.first)
        let ia = IAQueCuenta(porDefecto: comida.nombre)

        let tanda = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia)
        #expect(tanda == Categorizador.Tanda(porReglas: 0, peticiones: 4, porIA: 40))
        // Los comercios con más transacciones, primero.
        #expect(ia.preguntados == ["Super La Plaza", "Gimnasio Centro", "Cafetería Sol", "Quiosco"])

        // Y está guardado: lo ve otro contexto.
        let lectura = ModelContext(contenedor)
        let leidos = try guardados(lectura)
        #expect(leidos.count == 40)
        #expect(leidos.allSatisfy { $0.categoriaID == comida.id && $0.origenCategoria == .ia })
        #expect(!contexto.hasChanges)
    }

    @Test("Dos arranques seguidos: una sola tanda, y al modelo se le pregunta una vez por comercio")
    func unaSolaTanda() async throws {
        let contexto = try baseDeDatos([("Super La Plaza", 6), ("Gimnasio Centro", 5), ("Cafetería Sol", 4), ("Quiosco", 3)])
        let comida = try #require(deGasto.first)
        let ia = IAQueCuenta(porDefecto: comida.nombre)

        // Como en la app: dos tareas lanzadas a la vez, al arrancar y al pasar a primer plano.
        let primera = Task { await Categorizador.categorizarPendientes(contexto: contexto, ia: ia) }
        let segunda = Task { await Categorizador.categorizarPendientes(contexto: contexto, ia: ia) }
        let resultados = [await primera.value, await segunda.value]

        // Una de las dos encontró la tanda en marcha y volvió sin hacer nada.
        #expect(resultados.compactMap { $0 }.count == 1)
        #expect(resultados.compactMap { $0 }.first?.peticiones == 4)
        #expect(ia.preguntados.count == 4)
        #expect(Set(ia.preguntados).count == 4)
        #expect(try sinCategoria(contexto) == 0)

        // Y la siguiente, ya con todo hecho, no pregunta nada.
        let tercera = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia)
        #expect(tercera == Categorizador.Tanda())
        #expect(ia.preguntados.count == 4)
    }

    @Test("Lo que llega mientras hay una tanda en marcha se categoriza al terminar esta, sin repetir preguntas")
    func otraVuelta() async throws {
        let contexto = try baseDeDatos([("Super La Plaza", 3), ("Gimnasio Centro", 2)])
        let comida = try #require(deGasto.first)
        let ia = IAQueCuenta(porDefecto: comida.nombre)

        let enMarcha = Task { await Categorizador.categorizarPendientes(contexto: contexto, ia: ia) }
        // Deja que la tanda empiece y, con ella esperando al modelo, llega un pago nuevo.
        try await Task.sleep(for: .milliseconds(2))
        contexto.insert(MovimientoGuardado(Movimiento(
            fecha: Date(timeIntervalSince1970: 1_790_500_000), importe: -7, comercio: "Panadería Nueva",
            origen: .applePay, estado: .porRevisar)))
        try contexto.save()
        let colada = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia)
        let tanda = await enMarcha.value

        // Según quién llegue antes, la del pago nuevo se hace sola o la hace la que estaba en
        // marcha en otra vuelta. De las dos formas: todo categorizado y tres preguntas.
        #expect(try sinCategoria(contexto) == 0)
        #expect(ia.preguntados.sorted() == ["Gimnasio Centro", "Panadería Nueva", "Super La Plaza"])
        #expect((tanda?.peticiones ?? 0) + (colada?.peticiones ?? 0) == 3)
    }

    @Test("Con tope, cada tanda pregunta por los comercios con más transacciones y deja el resto para la siguiente")
    func tope() async throws {
        let contexto = try baseDeDatos([("Uno", 1), ("Cinco", 5), ("Tres", 3), ("Cuatro", 4), ("Dos", 2)])
        let comida = try #require(deGasto.first)
        let ia = IAQueCuenta(porDefecto: comida.nombre)

        let primera = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia, tope: 2)
        #expect(primera == Categorizador.Tanda(porReglas: 0, peticiones: 2, porIA: 9))
        #expect(ia.preguntados == ["Cinco", "Cuatro"])
        #expect(try sinCategoria(contexto) == 6)

        let segunda = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia, tope: 2)
        #expect(segunda?.peticiones == 2)
        #expect(ia.preguntados == ["Cinco", "Cuatro", "Tres", "Dos"])
        let tercera = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia, tope: 2)
        #expect(tercera?.porIA == 1)
        #expect(try sinCategoria(contexto) == 0)
        #expect(PendientesDeCategoria.topePorTanda == 60)
    }

    @Test("Un comercio que el modelo no sabe clasificar no se vuelve a preguntar ni tapa a los demás")
    func sinRespuesta() async throws {
        let contexto = try baseDeDatos([("Raro Uno", 9), ("Raro Dos", 8), ("Super La Plaza", 3), ("Quiosco", 2)])
        let comida = try #require(deGasto.first)
        // Responde solo por los dos últimos; y una categoría que no existe tampoco vale.
        let ia = IAQueCuenta(respuestas: [
            "super la plaza": comida.nombre, "quiosco": comida.nombre, "raro dos": "Categoría inventada",
        ])

        let primera = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia, tope: 2)
        #expect(primera == Categorizador.Tanda(porReglas: 0, peticiones: 2, porIA: 0))
        #expect(ia.preguntados == ["Raro Uno", "Raro Dos"])

        let segunda = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia, tope: 2)
        #expect(segunda == Categorizador.Tanda(porReglas: 0, peticiones: 2, porIA: 5))
        #expect(ia.preguntados == ["Raro Uno", "Raro Dos", "Super La Plaza", "Quiosco"])

        // Quedan los dos raros, y ya no se pregunta más por ellos.
        let tercera = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia, tope: 2)
        #expect(tercera == Categorizador.Tanda())
        #expect(ia.preguntados.count == 4)
        #expect(try sinCategoria(contexto) == 17)
    }

    @Test("Si el modelo deja de responder, la tanda se deja a la tercera")
    func elModeloNoResponde() async throws {
        let contexto = try baseDeDatos((1...8).map { ("Comercio \($0)", 9 - $0) })
        let ia = IAQueCuenta()
        let tanda = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia)
        #expect(tanda?.peticiones == Categorizador.fallosSeguidosParaDejarlo)
        #expect(ia.preguntados == ["Comercio 1", "Comercio 2", "Comercio 3"])
        #expect(try sinCategoria(contexto) == 36)
    }

    @Test("Las reglas van primero y sin preguntar al modelo; con Apple Intelligence apagada también")
    func reglas() async throws {
        let contexto = try baseDeDatos([("Super La Plaza", 5), ("SUPER LA PLAZA CENTRO", 2), ("Gimnasio Centro", 3)])
        let comida = try #require(deGasto.first)
        let otra = try #require(deGasto.dropFirst().first)
        contexto.insert(ReglaGuardada(Regla.nueva(para: "Super La Plaza", categoriaID: comida.id)))
        try contexto.save()

        // Apagada: solo las reglas.
        let apagada = await Categorizador.categorizarPendientes(contexto: contexto, ia: IAApagada())
        #expect(apagada == Categorizador.Tanda(porReglas: 7, peticiones: 0, porIA: 0))
        let conRegla = try guardados(contexto).filter { $0.categoriaID == comida.id }
        #expect(conRegla.count == 7)
        #expect(conRegla.allSatisfy { $0.origenCategoria == .regla })
        #expect(try sinCategoria(contexto) == 3)

        // Encendida: solo se pregunta por lo que no tiene regla.
        let ia = IAQueCuenta(porDefecto: otra.nombre)
        let encendida = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia)
        #expect(encendida == Categorizador.Tanda(porReglas: 0, peticiones: 1, porIA: 3))
        #expect(ia.preguntados == ["Gimnasio Centro"])
    }

    @Test("No se toca lo confirmado, los ingresos, lo que ya tiene categoría ni lo que no tiene comercio")
    func loQueNoEsPendiente() async throws {
        let contexto = try baseDeDatos([("Super La Plaza", 2)])
        let comida = try #require(deGasto.first)
        let otra = try #require(deGasto.dropFirst().first)
        let fecha = Date(timeIntervalSince1970: 1_790_600_000)
        let ajenos = [
            Movimiento(fecha: fecha, importe: -5, comercio: "Super La Plaza", estado: .confirmado),
            Movimiento(fecha: fecha, importe: 50, comercio: "Super La Plaza", estado: .porRevisar),
            Movimiento(fecha: fecha, importe: -5, comercio: "Super La Plaza", estado: .porRevisar, categoriaID: otra.id,
                       origenCategoria: .usuario),
            Movimiento(fecha: fecha, importe: -5, conceptoOriginal: "CARGO", estado: .porRevisar),
        ]
        for ajeno in ajenos { contexto.insert(MovimientoGuardado(ajeno)) }
        try contexto.save()

        let ia = IAQueCuenta(porDefecto: comida.nombre)
        let tanda = await Categorizador.categorizarPendientes(contexto: contexto, ia: ia)
        #expect(tanda == Categorizador.Tanda(porReglas: 0, peticiones: 1, porIA: 2))
        let despues = try guardados(contexto)
        for ajeno in ajenos {
            let guardado = try #require(despues.first { $0.id == ajeno.id })
            #expect(guardado.categoriaID == ajeno.categoriaID)
        }
    }
}
