import EconoMyCore
import Foundation
import SwiftData
import Synchronization
import Testing
@testable import EconoMy

/// Paso 5.6: las consultas de precios no llevan cookies ni dejan nada guardado, y lo que la
/// app dice que envía es lo que envía.
@Suite("La red de los precios automáticos")
struct RedDePreciosTests {

    @Test("La sesión no guarda ni envía cookies, ni guarda respuestas ni credenciales")
    func sesion() {
        let configuracion = ServicioPrecios.configuracionDeRed
        #expect(configuracion.httpCookieStorage == nil)
        #expect(!configuracion.httpShouldSetCookies)
        #expect(configuracion.httpCookieAcceptPolicy == .never)
        #expect(configuracion.urlCache == nil)
        #expect(configuracion.requestCachePolicy == .reloadIgnoringLocalCacheData)
        #expect(configuracion.urlCredentialStorage == nil)
        // Y no es la compartida de la app, que sí guarda cookies.
        #expect(ServicioPrecios.sesion !== URLSession.shared)
    }

    @Test("La petición solo lleva el nombre de la app: ni cookies ni otras cabeceras")
    func peticion() throws {
        let url = try #require(Cotizaciones.urlBusqueda("XX0000000001"))
        let peticion = ServicioPrecios.peticion(url)
        #expect(peticion.url == url)
        #expect(!peticion.httpShouldHandleCookies)
        #expect(peticion.allHTTPHeaderFields == ["User-Agent": "EconoMy/1.0"])
        #expect(peticion.cachePolicy == .reloadIgnoringLocalCacheData)
        #expect(peticion.httpBody == nil)
        #expect(peticion.httpMethod == "GET")
    }

    @Test("El texto de Ajustes dice lo que se envía: el ISIN, el nombre de una cripto, el símbolo y la IP")
    func texto() {
        let texto = TextosDePrivacidad.preciosAutomaticos
        #expect(!texto.contains("Solo envía eso"))
        #expect(texto.contains("ISIN"))
        #expect(texto.contains("en una cripto sin ISIN, el nombre que le pusiste"))
        #expect(texto.contains("símbolo"))
        #expect(texto.contains("dirección IP"))
        #expect(texto.contains("sin cookies"))
        #expect(texto.contains("Nunca se envía cuántas participaciones tienes ni ningún importe"))
        #expect(!texto.contains("\n"))
    }
}

/// Las direcciones que la app ha pedido durante una prueba.
final class DireccionesPedidas: Sendable {
    private let lista = Mutex<[URL]>([])

    func apuntar(_ url: URL) {
        lista.withLock { $0.append(url) }
    }

    var todas: [URL] { lista.withLock { $0 } }
}

/// Lo que sale hacia el servicio de precios. Va en la misma serie que las demás pruebas que
/// cambian la red de `ServicioPrecios`, para que no se pisen.
extension EsperasTests {

    private func respuestaDeBusqueda(simbolo: String, nombre: String, tipo: String) -> Data {
        Data("""
        {"count":1,"quotes":[{"exchange":"AMS","shortname":"\(nombre)","quoteType":"\(tipo)","symbol":"\(simbolo)","longname":"\(nombre)"}],"news":[]}
        """.utf8)
    }

    private func respuestaDeGrafica(simbolo: String) -> Data {
        let ahora = Int(Date.now.timeIntervalSince1970)
        return Data("""
        {"chart":{"result":[{"meta":{"currency":"EUR","symbol":"\(simbolo)","exchangeName":"AMS","instrumentType":"ETF",\
        "regularMarketTime":\(ahora),"regularMarketPrice":32.10},\
        "timestamp":[\(ahora - 86_400),\(ahora)],"indicators":{"quote":[{"close":[31.95,32.10]}]}}],"error":null}}
        """.utf8)
    }

    /// Una cartera con una cuenta, un activo y una compra de 3,125 participaciones, y la red
    /// de mentira puesta: apunta cada dirección pedida.
    private func carteraEspiada(
        _ activo: Activo, simbolo: String, nombreDelServicio: String, tipoDelServicio: String
    ) throws -> (ModelContext, DireccionesPedidas) {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let cuenta = Cuenta(
            nombre: "Bróker Norte", entidad: "Bróker Norte", saldoInicial: Decimal(string: "9876.54") ?? 0,
            fechaSaldoInicial: .now.addingTimeInterval(-40 * 24 * 3600))
        contexto.insert(CuentaGuardada(cuenta))
        var conCuenta = activo
        conCuenta.cuentaID = cuenta.id
        contexto.insert(ActivoGuardado(conCuenta))
        contexto.insert(OperacionGuardada(Operacion(
            activoID: activo.id, fecha: .now.addingTimeInterval(-30 * 24 * 3600), tipo: .compra,
            cantidad: Decimal(string: "3.125") ?? 0, precio: Decimal(string: "31.5") ?? 0)))
        try contexto.save()

        let pedidas = DireccionesPedidas()
        let busqueda = respuestaDeBusqueda(simbolo: simbolo, nombre: nombreDelServicio, tipo: tipoDelServicio)
        let grafica = respuestaDeGrafica(simbolo: simbolo)
        ServicioPrecios.descarga = { url in
            pedidas.apuntar(url)
            return url.path.hasSuffix("/search") ? busqueda : grafica
        }
        return (contexto, pedidas)
    }

    /// Comprueba que cada dirección va al servicio por HTTPS y que solo lleva textos de
    /// `admitidos` (más los parámetros fijos de la consulta).
    private func comprobar(_ pedidas: [URL], admitidos: Set<String>) {
        let fijos: Set<String> = ["quotesCount=10", "newsCount=0", "listsCount=0", "interval=1d"]
        for url in pedidas {
            let partes = URLComponents(url: url, resolvingAgainstBaseURL: false)
            #expect(partes?.scheme == "https")
            #expect(partes?.host == "query1.finance.yahoo.com")
            #expect(partes?.user == nil)
            #expect(partes?.fragment == nil)
            for parametro in partes?.queryItems ?? [] {
                let valor = parametro.value ?? ""
                switch parametro.name {
                case "q":
                    #expect(admitidos.contains(valor), "Se ha buscado «\(valor)»")
                case "range":
                    #expect(valor.count <= 3, "Rango «\(valor)»")
                default:
                    #expect(fijos.contains("\(parametro.name)=\(valor)"), "Parámetro «\(parametro.name)=\(valor)»")
                }
            }
            if url.path.hasPrefix("/v8/finance/chart/") {
                #expect(admitidos.contains(url.lastPathComponent), "Se ha pedido «\(url.lastPathComponent)»")
            } else {
                #expect(url.path == "/v1/finance/search")
            }
            // Ni la cantidad, ni el precio de compra, ni el saldo, ni la cuenta.
            let entera = url.absoluteString.removingPercentEncoding ?? url.absoluteString
            for prohibido in ["3.125", "3,125", "3125", "31.5", "31,5", "9876", "Bróker", "Norte"] {
                #expect(!entera.contains(prohibido), "«\(prohibido)» va en \(url.path)")
            }
        }
    }

    @Test("De un fondo se envía su ISIN y lo que el propio servicio devuelve: ni cantidades ni importes")
    func loQueSeEnviaDeUnFondo() async throws {
        let original = ServicioPrecios.descarga
        defer { ServicioPrecios.descarga = original }
        let activo = Activo(isin: "XX0000000001", nombre: "Mi fondo del mundo", tipo: .etf)
        let (contexto, pedidas) = try carteraEspiada(
            activo, simbolo: "PRUEBA.AS", nombreDelServicio: "Fondo de prueba UCITS", tipoDelServicio: "ETF")

        _ = await ServicioPrecios.actualizar(contexto: contexto, forzar: true, aunqueDesactivados: true)

        let todas = pedidas.todas
        let primera = try #require(todas.first)
        let buscado = URLComponents(url: primera, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value
        #expect(buscado == "XX0000000001")
        // El nombre que le puso el usuario no sale: solo el ISIN, y el nombre y el símbolo que da el servicio.
        comprobar(todas, admitidos: ["XX0000000001", "Fondo de prueba UCITS", "PRUEBA.AS"])
        #expect(!todas.contains { ($0.absoluteString.removingPercentEncoding ?? "").contains("Mi fondo") })
    }

    @Test("De una cripto sin ISIN se envía el nombre que le pusiste, y nada más")
    func loQueSeEnviaDeUnaCripto() async throws {
        let original = ServicioPrecios.descarga
        defer { ServicioPrecios.descarga = original }
        let activo = Activo(isin: "", nombre: "Moneda de prueba", tipo: .cripto)
        let (contexto, pedidas) = try carteraEspiada(
            activo, simbolo: "PRB-EUR", nombreDelServicio: "Moneda de prueba EUR", tipoDelServicio: "CRYPTOCURRENCY")

        _ = await ServicioPrecios.actualizar(contexto: contexto, forzar: true, aunqueDesactivados: true)

        let todas = pedidas.todas
        let primera = try #require(todas.first)
        let buscado = URLComponents(url: primera, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value
        #expect(buscado == "Moneda de prueba")
        comprobar(todas, admitidos: ["Moneda de prueba", "Moneda de prueba EUR", "PRB-EUR"])
    }
}
