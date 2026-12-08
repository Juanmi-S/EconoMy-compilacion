import EconoMyCore
import Foundation
import SwiftData

/// Los precios de los activos por internet (PRD, INV-4), de Yahoo Finance y sin clave. Se envía
/// el ISIN de cada activo (en una cripto sin ISIN, su nombre) y, después, el nombre y el símbolo
/// que el propio servicio devuelve: nunca cantidades ni importes. Las peticiones van sin
/// cookies y no dejan nada guardado (`configuracionDeRed`).
@MainActor
enum ServicioPrecios {
    /// Ajustes → Inversiones → «Precios automáticos». Desactivado de serie.
    nonisolated static let claveActivados = "preciosAutomaticos"
    private static let claveUltima = "preciosUltimaActualizacion"
    private static let claveNoEncontrados = "preciosNoEncontrados"
    /// Al abrir la app, como mucho una vez cada 15 minutos.
    private static let margen: TimeInterval = 15 * 60
    private static var enCurso = false
    /// De dónde salen los datos. Solo se cambia en las pruebas, por una red inventada.
    static var descarga: @Sendable (URL) async throws -> Data = { url in try await descargar(url) }

    enum Resultado: Equatable {
        case hecho(actualizados: Int)
        case sinConexion
        case desactivados
        case reciente
    }

    static var activados: Bool { UserDefaults.standard.bool(forKey: claveActivados) }

    static var ultimaActualizacion: Date? {
        let segundos = UserDefaults.standard.double(forKey: claveUltima)
        return segundos > 0 ? Date(timeIntervalSince1970: segundos) : nil
    }

    /// Los activos que no aparecen en Yahoo Finance con su ISIN o su nombre.
    static var noEncontrados: Set<UUID> {
        Set((UserDefaults.standard.stringArray(forKey: claveNoEncontrados) ?? []).compactMap(UUID.init(uuidString:)))
    }

    /// Al cambiar el ISIN, el nombre o el tipo de un activo se vuelve a buscar.
    static func olvidarCotizacion(de activo: ActivoGuardado) {
        activo.ticker = ""
        marcar(activo.id, encontrado: true)
    }

    /// Pide el precio de todos los activos (o de `soloActivo`). `forzar` se salta el margen de
    /// 15 minutos (al deslizar hacia abajo); `aunqueDesactivados` es para las capturas.
    @discardableResult
    static func actualizar(
        contexto: ModelContext, forzar: Bool = false, soloActivo: UUID? = nil, aunqueDesactivados: Bool = false
    ) async -> Resultado {
        guard activados || aunqueDesactivados else { return .desactivados }
        if !forzar, let ultima = ultimaActualizacion, Date.now.timeIntervalSince(ultima) < margen { return .reciente }
        guard !enCurso else { return .reciente }
        enCurso = true
        defer { enCurso = false }

        // Copias de los datos: cada petición es una espera, y durante ella el usuario puede
        // borrar el activo o cambiarlo por otro. Leer después un dato borrado cierra la app.
        let activos = contexto.leer(FetchDescriptor<ActivoGuardado>())
            .filter { soloActivo == nil || $0.id == soloActivo }
            .map(\.nucleo)
        let precios = contexto.leer(FetchDescriptor<PrecioGuardado>()).map(\.nucleo)
        var cambios: [String: Cotizaciones.Lectura] = [:]
        var actualizados = 0
        var fallosDeRed = 0
        var hayQueGuardar = false

        for activo in activos {
            let ultimo = precios.filter { $0.activoID == activo.id }.map(\.fecha).max()
            let rango = Cotizaciones.rango(desdeUltimoPrecio: ultimo, hoy: .now)
            do {
                let leido = try await leer(activo, rango: rango, cambios: &cambios)
                // Tras la espera se vuelve a buscar: si ya no existe o es otro producto, no se toca.
                guard let guardado = vivo(activo, en: contexto) else { continue }
                if guardado.ticker != leido.ticker {
                    guardado.ticker = leido.ticker
                    hayQueGuardar = true
                }
                guard let lectura = leido.lectura else {
                    marcar(activo.id, encontrado: false)
                    continue
                }
                marcar(activo.id, encontrado: true)
                aplicar(lectura, a: activo.id, contexto: contexto)
                actualizados += 1
                hayQueGuardar = true
            } catch let error as URLError {
                // Sin conexión fallan todos a la vez: al registro va solo el primero.
                if fallosDeRed == 0 { Diagnostico.compartido.error(.precios, error) }
                fallosDeRed += 1
            } catch {
                // Una respuesta rara de un activo no debe parar los demás.
                Diagnostico.compartido.error(.precios, error)
                continue
            }
        }

        if hayQueGuardar { contexto.guardar() }
        if actualizados > 0 {
            UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: claveUltima)
        }
        if actualizados == 0 && fallosDeRed > 0 { return .sinConexion }
        return .hecho(actualizados: actualizados)
    }

    // MARK: - Pasos

    /// El activo guardado, si sigue existiendo y sigue siendo el mismo producto que cuando se
    /// pidió su precio.
    private static func vivo(_ activo: Activo, en contexto: ModelContext) -> ActivoGuardado? {
        let guardado = contexto.leer(FetchDescriptor<ActivoGuardado>()).first { $0.id == activo.id }
        guard let guardado, guardado.isin == activo.isin, guardado.nombre == activo.nombre, guardado.tipo == activo.tipo
        else { return nil }
        return guardado
    }

    /// La lectura en euros del activo (nil si no aparece en Yahoo Finance) y la cotización que
    /// hay que recordar para la próxima vez. Trabaja con una copia: no toca el almacén.
    private static func leer(
        _ activo: Activo, rango: String, cambios: inout [String: Cotizaciones.Lectura]
    ) async throws -> (lectura: Cotizaciones.Lectura?, ticker: String) {
        // La cotización ya elegida otras veces.
        if !activo.ticker.isEmpty {
            do {
                let lectura = try await grafica(activo.ticker, rango: rango)
                if let convertida = try await enEuros(lectura, rango: rango, cambios: &cambios) {
                    return (convertida, activo.ticker)
                }
            } catch is Cotizaciones.Fallo {
                // Ya no vale: se busca otra.
            }
        }

        // Buscarla: la primera que cotice en euros o, si no hay, la primera, pasada a euros.
        var primera: Cotizaciones.Lectura?
        let encontrados = try await candidatos(de: activo)
        for simbolo in Cotizaciones.simbolosAProbar(encontrados, tipo: activo.tipo).prefix(4) {
            let lectura: Cotizaciones.Lectura
            do {
                lectura = try await grafica(simbolo, rango: rango)
            } catch is Cotizaciones.Fallo {
                continue
            }
            if lectura.moneda == "EUR" { return (lectura, simbolo) }
            if primera == nil { primera = lectura }
        }
        guard let primera, let convertida = try await enEuros(primera, rango: rango, cambios: &cambios) else {
            return (nil, "")
        }
        return (convertida, primera.simbolo)
    }

    /// Por ISIN y, con el nombre que devuelve, las otras bolsas del mismo producto. Sin ISIN
    /// solo se busca por nombre una cripto: un nombre como «MSCI World» daría otro producto.
    private static func candidatos(de activo: Activo) async throws -> [Cotizaciones.Candidato] {
        let isin = activo.isin.limpio
        if !isin.isEmpty {
            let porISIN = try await buscar(isin)
            if let nombre = porISIN.first?.nombre, !nombre.isEmpty {
                let porNombre = (try? await buscar(nombre)) ?? []
                return Cotizaciones.unir(porISIN: porISIN, porNombre: porNombre)
            }
            if !porISIN.isEmpty || activo.tipo != .cripto { return porISIN }
        }
        guard activo.tipo == .cripto, !activo.nombre.limpio.isEmpty else { return [] }
        return try await buscar(activo.nombre.limpio)
    }

    private static func enEuros(
        _ lectura: Cotizaciones.Lectura, rango: String, cambios: inout [String: Cotizaciones.Lectura]
    ) async throws -> Cotizaciones.Lectura? {
        switch Cotizaciones.conversion(desde: lectura.moneda) {
        case .ninguna:
            return lectura
        case .desconocida:
            return nil
        case let .cambio(simbolo, divisor):
            let cambio: Cotizaciones.Lectura
            if let guardado = cambios[simbolo] {
                cambio = guardado
            } else {
                cambio = try await grafica(simbolo, rango: "3mo")
                cambios[simbolo] = cambio
            }
            return Cotizaciones.enEuros(lectura, cambio: cambio, divisor: divisor)
        }
    }

    private static func aplicar(_ lectura: Cotizaciones.Lectura, a activoID: UUID, contexto: ModelContext) {
        // Los precios se leen ahora, no antes de la espera.
        let guardados = contexto.leer(FetchDescriptor<PrecioGuardado>()).filter { $0.activoID == activoID }
        let cambios = Cotizaciones.cambios(lectura, activoID: activoID, existentes: guardados.map(\.nucleo))
        for nuevo in cambios.nuevos {
            contexto.insert(PrecioGuardado(nuevo))
        }
        if let actualizacion = cambios.actualizar,
           let guardado = guardados.first(where: { $0.fecha == actualizacion.anterior.fecha && $0.valor == actualizacion.anterior.valor }) {
            guardado.fecha = actualizacion.nuevo.fecha
            guardado.valor = actualizacion.nuevo.valor
        }
    }

    // MARK: - Red

    private static func buscar(_ texto: String) async throws -> [Cotizaciones.Candidato] {
        guard let url = Cotizaciones.urlBusqueda(texto) else { return [] }
        return try Cotizaciones.leerBusqueda(try await pedir(url))
    }

    private static func grafica(_ simbolo: String, rango: String) async throws -> Cotizaciones.Lectura {
        guard let url = Cotizaciones.urlGrafica(simbolo, rango: rango) else { throw Cotizaciones.Fallo.sinDatos }
        return try Cotizaciones.leerGrafica(try await pedir(url))
    }

    private static func pedir(_ url: URL) async throws -> Data {
        try await descarga(url)
    }

    /// La sesión de los precios no es la compartida de la app: no guarda ni envía cookies, y
    /// no guarda respuestas ni credenciales. Así el servicio no puede enlazar una consulta
    /// con la siguiente por nada que la app conserve.
    nonisolated static var configuracionDeRed: URLSessionConfiguration {
        let configuracion = URLSessionConfiguration.ephemeral
        configuracion.httpCookieStorage = nil
        configuracion.httpShouldSetCookies = false
        configuracion.httpCookieAcceptPolicy = .never
        configuracion.urlCache = nil
        configuracion.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuracion.urlCredentialStorage = nil
        return configuracion
    }

    nonisolated static let sesion = URLSession(configuration: configuracionDeRed)

    /// Una petición que se presenta como EconoMy y no lleva nada más: ni cookies ni otras
    /// cabeceras.
    nonisolated static func peticion(_ url: URL) -> URLRequest {
        var peticion = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        peticion.httpShouldHandleCookies = false
        peticion.setValue("EconoMy/1.0", forHTTPHeaderField: "User-Agent")
        return peticion
    }

    /// Si Yahoo frena (429) o falla el servidor, cuenta como fallo de red: se reintentará la
    /// próxima vez.
    nonisolated private static func descargar(_ url: URL) async throws -> Data {
        let (datos, respuesta) = try await sesion.data(for: peticion(url))
        if let http = respuesta as? HTTPURLResponse, http.statusCode == 429 || http.statusCode >= 500 {
            throw URLError(.cannotLoadFromNetwork)
        }
        return datos
    }

    private static func marcar(_ id: UUID, encontrado: Bool) {
        var conjunto = noEncontrados
        if encontrado { conjunto.remove(id) } else { conjunto.insert(id) }
        UserDefaults.standard.set(conjunto.map(\.uuidString), forKey: claveNoEncontrados)
    }
}
