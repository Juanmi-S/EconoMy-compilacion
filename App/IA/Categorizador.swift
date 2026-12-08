import EconoMyCore
import Foundation
import SwiftData

/// Pone categoría a los movimientos: primero las reglas del usuario y, si no hay regla,
/// la IA (PRD, CAT-1). Nunca bloquea: si la IA no responde, el movimiento queda sin categoría.
@MainActor
enum Categorizador {

    /// Hasta 10 comercios que el usuario ya ha clasificado, como ejemplos para el modelo.
    static func ejemplos(contexto: ModelContext) -> [EjemploCategoria] {
        let categorias = contexto.leer(FetchDescriptor<CategoriaGuardada>())
        let nombres = Dictionary(categorias.map { ($0.id, $0.nombre) }, uniquingKeysWith: { primero, _ in primero })
        var descriptor = FetchDescriptor<MovimientoGuardado>(sortBy: [SortDescriptor(\.fecha, order: .reverse)])
        descriptor.fetchLimit = 200
        let recientes = contexto.leer(descriptor)

        var vistos = Set<String>()
        var ejemplos: [EjemploCategoria] = []
        for movimiento in recientes where movimiento.estado == .confirmado && !movimiento.comercio.isEmpty {
            guard let id = movimiento.categoriaID, let nombre = nombres[id] else { continue }
            guard vistos.insert(movimiento.comercio.lowercased()).inserted else { continue }
            ejemplos.append(EjemploCategoria(comercio: movimiento.comercio, categoria: nombre))
            if ejemplos.count == 10 { break }
        }
        return ejemplos
    }

    /// Anota lo que ha tardado la sugerencia, solo si la operación terminó con respuesta. `conLimite`
    /// devuelve `nil` tanto si el modelo no ha entendido como si vence el límite o se cancela; en
    /// esos dos últimos casos el vencimiento ya está anotado aparte y un tiempo normal falsearía
    /// la estadística de Diagnóstico. Un `nil` que llega antes del límite sí es una operación terminada.
    private static func anotarTiempo(
        sugerida: String?, inicio: ContinuousClock.Instant, limite: Double, registro: Diagnostico
    ) {
        if sugerida == nil, Task.isCancelled || Diagnostico.segundos(desde: inicio) >= limite { return }
        registro.tiempo(.sugerirCategoria, desde: inicio)
    }

    /// Categoría para un gasto. Devuelve el id y quién la puso.
    static func categorizar(
        comercio: String, importe: Decimal, contexto: ModelContext, ia: any ServicioIA, limite: Double,
        registro: Diagnostico = .compartido
    ) async -> (UUID, OrigenCategoria)? {
        let reglas = contexto.leer(FetchDescriptor<ReglaGuardada>()).map(\.nucleo)
        if let regla = MotorDeReglas.regla(para: comercio, en: reglas) {
            return (regla.categoriaID, .regla)
        }
        guard ia.disponible else { return nil }

        // Solo nombres e identificadores: durante la espera el usuario puede borrar una categoría,
        // y leer después un dato borrado cierra la app.
        let categorias = contexto.leer(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
            .filter { !$0.esIngreso && !$0.oculta }
            .map { (id: $0.id, nombre: $0.nombre) }
        let nombres = categorias.map(\.nombre)
        let ejemplos = ejemplos(contexto: contexto)
        // Lo que tarda la sugerencia queda en el registro de diagnóstico (TRD: menos de 2 s).
        let inicio = ContinuousClock.now
        let sugerida = await conLimite(segundos: limite, operacion: .sugerirCategoria, registro: registro) {
            await ia.sugerirCategoria(comercio: comercio, importe: importe, categorias: nombres, ejemplos: ejemplos)
        }
        anotarTiempo(sugerida: sugerida, inicio: inicio, limite: limite, registro: registro)
        guard let sugerida, let categoria = categorias.first(where: { $0.nombre == sugerida }) else { return nil }
        // Tras la espera: la categoría tiene que seguir existiendo.
        let id = categoria.id
        let sigue = FetchDescriptor<CategoriaGuardada>(predicate: #Predicate<CategoriaGuardada> { $0.id == id })
        guard contexto.contar(sigue) > 0 else { return nil }
        return (id, .ia)
    }

    /// Lo que ha hecho una llamada a `categorizarPendientes`.
    struct Tanda: Equatable {
        /// Transacciones a las que una regla del usuario ha puesto categoría.
        var porReglas = 0
        /// Peticiones hechas al modelo: una por comercio distinto.
        var peticiones = 0
        /// Transacciones a las que el modelo ha puesto categoría.
        var porIA = 0
    }

    /// Lo que se recuerda de cada almacén mientras la app está abierta.
    private final class EstadoDeTandas {
        var enMarcha = false
        /// Alguien pidió otra tanda mientras había una en marcha: se da otra vuelta al terminar.
        var otraPedida = false
        /// Comercios por los que ya se preguntó sin obtener respuesta. No se repiten hasta
        /// que se vuelva a abrir la app: si no, taparían siempre a los demás.
        var sinRespuesta: Set<String> = []
    }

    /// Por almacén y sin retenerlo: en la app solo hay uno; en las pruebas, uno por prueba.
    private static let estados = NSMapTable<ModelContainer, EstadoDeTandas>.weakToStrongObjects()

    private static func estadoDeTandas(de almacen: ModelContainer) -> EstadoDeTandas {
        if let suyo = estados.object(forKey: almacen) { return suyo }
        let nuevo = EstadoDeTandas()
        estados.setObject(nuevo, forKey: almacen)
        return nuevo
    }

    /// Cuántas veces seguidas puede quedarse el modelo sin responder antes de dejar la tanda.
    static let fallosSeguidosParaDejarlo = 3

    /// Categoriza los gastos por revisar que aún no tienen categoría: los que llegaron del
    /// Atajo cuando la IA tardó demasiado y los de un extracto recién importado. Se llama al
    /// abrir la app, al volver a ella y al importar.
    ///
    /// - Una sola tanda a la vez: si ya hay una en marcha, esta llamada vuelve enseguida con
    ///   `nil` y la que está en marcha da otra vuelta al terminar.
    /// - Primero las reglas del usuario, sin esperar a nadie.
    /// - Después, una petición al modelo por comercio distinto (no por transacción), con un
    ///   tope de comercios por tanda. Los demás esperan a la siguiente.
    /// - Se guarda cada pocos comercios, no solo al final.
    @discardableResult
    static func categorizarPendientes(
        contexto: ModelContext, ia: any ServicioIA, tope: Int = PendientesDeCategoria.topePorTanda,
        guardarCada: Int = 10, limite: Double = 10, registro: Diagnostico = .compartido
    ) async -> Tanda? {
        let estado = estadoDeTandas(de: contexto.container)
        guard !estado.enMarcha else {
            estado.otraPedida = true
            return nil
        }
        estado.enMarcha = true
        defer {
            estado.enMarcha = false
            estado.otraPedida = false
        }
        var tanda = Tanda()
        repeat {
            estado.otraPedida = false
            await vuelta(
                contexto: contexto, ia: ia, estado: estado, tope: tope, guardarCada: guardarCada, limite: limite,
                registro: registro, tanda: &tanda)
        } while estado.otraPedida && !Task.isCancelled
        return tanda
    }

    private static func vuelta(
        contexto: ModelContext, ia: any ServicioIA, estado: EstadoDeTandas, tope: Int, guardarCada: Int,
        limite: Double, registro: Diagnostico, tanda: inout Tanda
    ) async {
        let sinCategoria = FetchDescriptor<MovimientoGuardado>(predicate: #Predicate<MovimientoGuardado> { $0.categoriaID == nil })
        let pendientes = contexto.leer(sinCategoria).filter { esPendiente($0) }
        guard !pendientes.isEmpty else { return }
        let grupos = PendientesDeCategoria.grupos(pendientes.map {
            PendienteDeCategoria(id: $0.id, comercio: $0.comercio, importe: -$0.importe)
        })

        // 1. Las reglas del usuario. No hay espera: los que se acaban de leer siguen ahí.
        let reglas = contexto.leer(FetchDescriptor<ReglaGuardada>()).map(\.nucleo)
        var sinRegla: [GrupoPorCategorizar] = []
        if reglas.isEmpty {
            sinRegla = grupos
        } else {
            let porID = Dictionary(pendientes.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
            var conRegla = 0
            for grupo in grupos {
                guard let regla = MotorDeReglas.regla(para: grupo.comercio, en: reglas) else {
                    sinRegla.append(grupo)
                    continue
                }
                for id in grupo.movimientos {
                    guard let movimiento = porID[id] else { continue }
                    movimiento.categoriaID = regla.categoriaID
                    movimiento.origenCategoria = .regla
                    conRegla += 1
                }
            }
            if conRegla > 0 {
                tanda.porReglas += conRegla
                contexto.guardar()
            }
        }

        // 2. El modelo: una petición por comercio, hasta el tope.
        guard ia.disponible else { return }
        let porPreguntar = sinRegla.filter { !estado.sinRespuesta.contains($0.clave) }.prefix(max(0, tope))
        guard !porPreguntar.isEmpty else { return }
        // Solo nombres e identificadores: durante la espera el usuario puede borrar una categoría,
        // y leer después un dato borrado cierra la app.
        let categorias = contexto.leer(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
            .filter { !$0.esIngreso && !$0.oculta }
            .map { (id: $0.id, nombre: $0.nombre) }
        let nombres = categorias.map(\.nombre)
        let ejemplos = Self.ejemplos(contexto: contexto)

        var sinGuardar = 0
        var fallosSeguidos = 0
        for grupo in porPreguntar {
            if Task.isCancelled || fallosSeguidos >= fallosSeguidosParaDejarlo { break }
            tanda.peticiones += 1
            let comercio = grupo.comercio
            let importe = grupo.importe
            let inicio = ContinuousClock.now
            let sugerida = await conLimite(segundos: limite, operacion: .sugerirCategoria, registro: registro) {
                await ia.sugerirCategoria(comercio: comercio, importe: importe, categorias: nombres, ejemplos: ejemplos)
            }
            anotarTiempo(sugerida: sugerida, inicio: inicio, limite: limite, registro: registro)
            guard let sugerida, let categoria = categorias.first(where: { $0.nombre == sugerida }) else {
                estado.sinRespuesta.insert(grupo.clave)
                fallosSeguidos += 1
                continue
            }
            fallosSeguidos = 0
            // Tras la espera: la categoría tiene que seguir existiendo...
            let idCategoria = categoria.id
            let sigue = FetchDescriptor<CategoriaGuardada>(predicate: #Predicate<CategoriaGuardada> { $0.id == idCategoria })
            guard contexto.contar(sigue) > 0 else { continue }
            // ...y las transacciones se vuelven a buscar: tienen que seguir existiendo, seguir
            // sin categoría y ser del mismo comercio. La que haya puesto el usuario entretanto
            // no se pisa.
            let ids = grupo.movimientos
            let suyos = FetchDescriptor<MovimientoGuardado>(predicate: #Predicate<MovimientoGuardado> { ids.contains($0.id) })
            for movimiento in contexto.leer(suyos)
            where esPendiente(movimiento) && PendientesDeCategoria.clave(movimiento.comercio) == grupo.clave {
                movimiento.categoriaID = idCategoria
                movimiento.origenCategoria = .ia
                tanda.porIA += 1
            }
            sinGuardar += 1
            if sinGuardar >= max(1, guardarCada) {
                contexto.guardar()
                sinGuardar = 0
            }
        }
        if sinGuardar > 0 { contexto.guardar() }
    }

    /// Un gasto por revisar, con comercio y todavía sin categoría.
    private static func esPendiente(_ movimiento: MovimientoGuardado) -> Bool {
        movimiento.estado == .porRevisar && movimiento.categoriaID == nil && movimiento.importe < 0
            && !movimiento.comercio.isEmpty
    }

    /// Crea (o actualiza) la regla de un comercio y, si se pide, la aplica a los movimientos anteriores.
    static func aprender(comercio: String, categoriaID: UUID, aplicarAAnteriores: Bool, contexto: ModelContext) {
        let nueva = Regla.nueva(para: comercio, categoriaID: categoriaID)
        let existentes = contexto.leer(FetchDescriptor<ReglaGuardada>())
        if let existente = existentes.first(where: { $0.patron.lowercased() == nueva.patron.lowercased() && $0.tipo == .contiene }) {
            existente.categoriaID = categoriaID
            existente.creadaEn = .now
        } else {
            contexto.insert(ReglaGuardada(nueva))
        }

        if aplicarAAnteriores {
            let movimientos = contexto.leer(FetchDescriptor<MovimientoGuardado>())
            for movimiento in movimientos
            where movimiento.transferenciaPar == nil && MotorDeReglas.coincide(nueva, comercio: movimiento.comercio) {
                movimiento.categoriaID = categoriaID
                movimiento.origenCategoria = .regla
            }
        }
        contexto.guardar()
    }
}
