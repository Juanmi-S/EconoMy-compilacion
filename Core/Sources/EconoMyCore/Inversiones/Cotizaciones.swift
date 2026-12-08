import Foundation

/// Precios por internet (PRD, INV-4): qué preguntar a Yahoo Finance, cómo leer lo que responde,
/// qué cotización elegir y qué precios guardar. Aquí no hay red: la app hace las peticiones y
/// esto decide y calcula, para poder probarlo sin conexión.
public enum Cotizaciones {
    /// Una cotización que devuelve la búsqueda. Un mismo ETF cotiza en varias bolsas.
    public struct Candidato: Hashable, Sendable {
        public let simbolo: String
        /// Código de la bolsa en Yahoo: "GER" (Xetra), "AMS" (Ámsterdam), "LSE"...
        public let bolsa: String
        /// "ETF", "EQUITY", "MUTUALFUND", "CRYPTOCURRENCY"...
        public let tipo: String
        public let nombre: String

        public init(simbolo: String, bolsa: String, tipo: String, nombre: String) {
            self.simbolo = simbolo
            self.bolsa = bolsa
            self.tipo = tipo
            self.nombre = nombre
        }
    }

    /// Un precio con su fecha.
    public struct Cierre: Hashable, Sendable {
        public let fecha: Date
        public let valor: Decimal

        public init(fecha: Date, valor: Decimal) {
            self.fecha = fecha
            self.valor = valor
        }
    }

    /// Lo que se lee de una cotización: su moneda y un precio por día, del más antiguo al más
    /// reciente. El último es el precio actual, con su hora.
    public struct Lectura: Hashable, Sendable {
        public let simbolo: String
        public let moneda: String
        public let cierres: [Cierre]

        public init(simbolo: String, moneda: String, cierres: [Cierre]) {
            self.simbolo = simbolo
            self.moneda = moneda
            self.cierres = cierres
        }

        public var ultimo: Cierre? { cierres.last }
    }

    public enum Fallo: Error, Equatable {
        /// La respuesta no tiene la forma esperada.
        case respuestaIlegible
        /// Yahoo no tiene datos de ese símbolo (o no tiene precio).
        case sinDatos
    }

    /// Cómo pasar una cotización a euros.
    public enum Conversion: Equatable, Sendable {
        case ninguna
        /// Multiplicar por el cambio de `simbolo` (cuántos euros vale una unidad) y dividir por
        /// `divisor` (100 cuando la bolsa da el precio en peniques o céntimos).
        case cambio(simbolo: String, divisor: Decimal)
        case desconocida
    }

    // MARK: - Peticiones

    static let servidor = "query1.finance.yahoo.com"

    public static func urlBusqueda(_ texto: String) -> URL? {
        var componentes = URLComponents()
        componentes.scheme = "https"
        componentes.host = servidor
        componentes.path = "/v1/finance/search"
        componentes.queryItems = [
            URLQueryItem(name: "q", value: texto),
            URLQueryItem(name: "quotesCount", value: "10"),
            URLQueryItem(name: "newsCount", value: "0"),
            URLQueryItem(name: "listsCount", value: "0"),
        ]
        return componentes.url
    }

    public static func urlGrafica(_ simbolo: String, rango: String) -> URL? {
        var componentes = URLComponents()
        componentes.scheme = "https"
        componentes.host = servidor
        componentes.path = "/v8/finance/chart/\(simbolo)"
        componentes.queryItems = [
            URLQueryItem(name: "range", value: rango),
            URLQueryItem(name: "interval", value: "1d"),
        ]
        return componentes.url
    }

    /// Cuánta historia pedir: lo que falte desde el último precio guardado, hasta tres meses.
    public static func rango(desdeUltimoPrecio ultimo: Date?, hoy: Date) -> String {
        guard let ultimo else { return "3mo" }
        let dias = hoy.timeIntervalSince(ultimo) / 86_400
        if dias <= 4 { return "5d" }
        if dias <= 25 { return "1mo" }
        return "3mo"
    }

    // MARK: - Respuestas

    public static func leerBusqueda(_ datos: Data) throws -> [Candidato] {
        guard let respuesta = try? JSONDecoder().decode(RespuestaBusqueda.self, from: datos) else {
            throw Fallo.respuestaIlegible
        }
        return (respuesta.quotes ?? []).compactMap { cita in
            guard let simbolo = cita.symbol, !simbolo.isEmpty else { return nil }
            return Candidato(
                simbolo: simbolo, bolsa: cita.exchange ?? "", tipo: cita.quoteType ?? "",
                nombre: cita.longname ?? cita.shortname ?? "")
        }
    }

    /// Un precio por día y, al final, el precio actual con su hora. Los días posteriores al
    /// precio actual se descartan: en los fondos, Yahoo repite el último valor liquidativo.
    public static func leerGrafica(_ datos: Data, calendario: Calendar = .madrid) throws -> Lectura {
        guard let respuesta = try? JSONDecoder().decode(RespuestaGrafica.self, from: datos) else {
            throw Fallo.respuestaIlegible
        }
        guard let resultado = respuesta.chart.result?.first,
              let precio = resultado.meta.regularMarketPrice, precio > 0,
              let hora = resultado.meta.regularMarketTime
        else { throw Fallo.sinDatos }

        let actual = Cierre(fecha: Date(timeIntervalSince1970: hora), valor: decimal(precio))
        // Una respuesta de internet con una fecha o un precio fuera de `Cotas` no se guarda: la
        // copia de seguridad la rechazaría al restaurar.
        guard Cotas.admite(fecha: actual.fecha), Cotas.admite(importe: actual.valor) else { throw Fallo.sinDatos }
        let diaActual = calendario.startOfDay(for: actual.fecha)
        var porDia: [Date: Cierre] = [:]
        let marcas = resultado.timestamp ?? []
        let valores = resultado.indicators?.quote?.first?.close ?? []
        for (marca, valor) in zip(marcas, valores) {
            guard let valor, valor > 0 else { continue }
            let fecha = Date(timeIntervalSince1970: marca)
            let dia = calendario.startOfDay(for: fecha)
            guard dia < diaActual, Cotas.admite(fecha: fecha) else { continue }
            let cierre = Cierre(fecha: fecha, valor: decimal(valor))
            guard Cotas.admite(importe: cierre.valor) else { continue }
            porDia[dia] = cierre
        }
        let cierres = porDia.values.sorted { $0.fecha < $1.fecha } + [actual]
        return Lectura(simbolo: resultado.meta.symbol ?? "", moneda: resultado.meta.currency ?? "", cierres: cierres)
    }

    // MARK: - Elegir la cotización

    /// Los tipos de Yahoo que encajan con cada tipo de activo.
    static let tiposYahoo: [TipoActivo: Set<String>] = [
        .etf: ["ETF"],
        .accion: ["EQUITY"],
        .fondo: ["MUTUALFUND", "ETF"],
        .cripto: ["CRYPTOCURRENCY"],
        .bono: ["BOND", "ETF", "MUTUALFUND"],
    ]

    /// Lo que nunca es el precio de un activo propio.
    static let tiposDescartados: Set<String> = ["FUTURE", "OPTION", "INDEX", "CURRENCY"]

    /// Bolsas que cotizan en euros, de la que más negocia a la que menos.
    static let bolsasEnEuros = ["GER", "AMS", "MIL", "PAR", "MCE", "FRA", "BRU", "LIS", "VIE", "HEL", "DUS", "MUN", "STU", "BER", "HAM"]

    /// Junta lo encontrado por ISIN (normalmente una sola bolsa) con las otras bolsas del mismo
    /// producto, que solo aparecen al buscar por su nombre.
    public static func unir(porISIN: [Candidato], porNombre: [Candidato]) -> [Candidato] {
        guard let nombre = porISIN.first?.nombre, !nombre.isEmpty else { return porISIN }
        let clave = nombre.lowercased()
        var vistos = Set(porISIN.map(\.simbolo))
        var todos = porISIN
        for candidato in porNombre where candidato.nombre.lowercased() == clave && !vistos.contains(candidato.simbolo) {
            vistos.insert(candidato.simbolo)
            todos.append(candidato)
        }
        return todos
    }

    /// Los símbolos que probar, del mejor al peor: primero el tipo que encaja y las bolsas en
    /// euros. Una cripto en dólares se prueba antes en euros ("BTC-USD" → "BTC-EUR").
    public static func simbolosAProbar(_ candidatos: [Candidato], tipo: TipoActivo) -> [String] {
        let encajan = tiposYahoo[tipo] ?? []
        let validos = candidatos.enumerated().filter { !tiposDescartados.contains($0.element.tipo) }
        let ordenados = validos.sorted { a, b in
            let claveA = (encajan.contains(a.element.tipo) ? 0 : 1, bolsasEnEuros.firstIndex(of: a.element.bolsa) ?? 99, a.offset)
            let claveB = (encajan.contains(b.element.tipo) ? 0 : 1, bolsasEnEuros.firstIndex(of: b.element.bolsa) ?? 99, b.offset)
            return claveA < claveB
        }.map(\.element)

        var simbolos: [String] = []
        for candidato in ordenados {
            if tipo == .cripto, candidato.tipo == "CRYPTOCURRENCY", let guion = candidato.simbolo.lastIndex(of: "-") {
                let simboloEnEuros = String(candidato.simbolo[..<guion]) + "-EUR"
                if !simbolos.contains(simboloEnEuros) { simbolos.append(simboloEnEuros) }
            }
            if !simbolos.contains(candidato.simbolo) { simbolos.append(candidato.simbolo) }
        }
        return simbolos
    }

    // MARK: - Monedas

    public static func conversion(desde moneda: String) -> Conversion {
        switch moneda {
        case "EUR": return .ninguna
        case "GBp", "GBX": return .cambio(simbolo: "GBPEUR=X", divisor: 100)
        case "ZAc", "ZAC": return .cambio(simbolo: "ZAREUR=X", divisor: 100)
        case "ILA": return .cambio(simbolo: "ILSEUR=X", divisor: 100)
        default:
            let codigo = moneda.uppercased()
            guard codigo.count == 3, codigo.allSatisfy(\.isLetter) else { return .desconocida }
            return .cambio(simbolo: "\(codigo)EUR=X", divisor: 1)
        }
    }

    /// La lectura pasada a euros con el cambio de cada día (o el más reciente anterior).
    public static func enEuros(
        _ lectura: Lectura, cambio: Lectura, divisor: Decimal, calendario: Calendar = .madrid
    ) -> Lectura {
        let cambios = cambio.cierres.sorted { $0.fecha < $1.fecha }
        let cierres = lectura.cierres.compactMap { cierre -> Cierre? in
            let dia = calendario.startOfDay(for: cierre.fecha)
            let delDia = cambios.last { calendario.startOfDay(for: $0.fecha) <= dia } ?? cambios.first
            guard let tipo = delDia?.valor, divisor > 0 else { return nil }
            let valor = redondear(cierre.valor / divisor * tipo)
            // Pasado a euros puede salirse de `Cotas` (un cambio absurdo): ese día no se guarda.
            guard Cotas.admite(importe: valor) else { return nil }
            return Cierre(fecha: cierre.fecha, valor: valor)
        }
        return Lectura(simbolo: lectura.simbolo, moneda: "EUR", cierres: cierres)
    }

    // MARK: - Qué guardar

    /// Los precios que guardar de una lectura: uno por día. Los días que ya tienen precio se
    /// respetan, salvo el del precio actual, que se pone al día (durante el día cambia). Si a
    /// ese día ya hay un precio apuntado después, también se respeta.
    public struct Cambios: Equatable, Sendable {
        public var nuevos: [PrecioActivo] = []
        public var actualizar: Actualizacion?

        public init(nuevos: [PrecioActivo] = [], actualizar: Actualizacion? = nil) {
            self.nuevos = nuevos
            self.actualizar = actualizar
        }
    }

    /// El precio guardado de hoy (`anterior`) y lo que pasa a valer.
    public struct Actualizacion: Equatable, Sendable {
        public let anterior: PrecioActivo
        public let nuevo: PrecioActivo

        public init(anterior: PrecioActivo, nuevo: PrecioActivo) {
            self.anterior = anterior
            self.nuevo = nuevo
        }
    }

    public static func cambios(
        _ lectura: Lectura, activoID: UUID, existentes: [PrecioActivo], calendario: Calendar = .madrid
    ) -> Cambios {
        guard let actual = lectura.ultimo else { return Cambios() }
        let propios = existentes.filter { $0.activoID == activoID }
        let diasConPrecio = Set(propios.map { calendario.startOfDay(for: $0.fecha) })
        var resultado = Cambios()

        for cierre in lectura.cierres.dropLast() where !diasConPrecio.contains(calendario.startOfDay(for: cierre.fecha)) {
            resultado.nuevos.append(PrecioActivo(activoID: activoID, fecha: cierre.fecha, valor: cierre.valor))
        }

        let nuevo = PrecioActivo(activoID: activoID, fecha: actual.fecha, valor: actual.valor)
        let diaActual = calendario.startOfDay(for: actual.fecha)
        if let anterior = propios.filter({ calendario.startOfDay(for: $0.fecha) == diaActual }).max(by: { $0.fecha < $1.fecha }) {
            if anterior.fecha <= actual.fecha && anterior != nuevo {
                resultado.actualizar = Actualizacion(anterior: anterior, nuevo: nuevo)
            }
        } else {
            resultado.nuevos.append(nuevo)
        }
        return resultado
    }

    // MARK: - Cómo va

    /// Cuánto ha cambiado el último precio frente al último de un día anterior.
    public struct Variacion: Equatable, Sendable {
        public let anterior: PrecioActivo
        public let ultimo: PrecioActivo
        public var diferencia: Decimal { ultimo.valor - anterior.valor }
        public var fraccion: Decimal { anterior.valor > 0 ? diferencia / anterior.valor : 0 }
    }

    public static func variacion(_ precios: [PrecioActivo], calendario: Calendar = .madrid) -> Variacion? {
        let ordenados = precios.sorted { $0.fecha < $1.fecha }
        guard let ultimo = ordenados.last else { return nil }
        let dia = calendario.startOfDay(for: ultimo.fecha)
        guard let anterior = ordenados.last(where: { calendario.startOfDay(for: $0.fecha) < dia }) else { return nil }
        return Variacion(anterior: anterior, ultimo: ultimo)
    }

    /// Un precio por día (el último de cada día) desde una fecha, para la gráfica.
    public static func serie(_ precios: [PrecioActivo], desde inicio: Date, calendario: Calendar = .madrid) -> [PrecioActivo] {
        var porDia: [Date: PrecioActivo] = [:]
        for precio in precios where precio.fecha >= inicio {
            let dia = calendario.startOfDay(for: precio.fecha)
            if let guardado = porDia[dia], guardado.fecha > precio.fecha { continue }
            porDia[dia] = precio
        }
        return porDia.values.sorted { $0.fecha < $1.fecha }
    }

    // MARK: - Ayudas

    /// Yahoo da los precios como número de coma flotante: 125.81999969482422 → 125,82.
    /// Los muy bajos conservan sus cifras: 1.2e-05 → 0,000012.
    static func decimal(_ valor: Double) -> Decimal {
        guard valor.isFinite else { return 0 }
        return redondear(Decimal(valor))
    }

    /// Cuatro decimales (los fondos dan el valor liquidativo así: 63,2753), o más si el precio
    /// no llega a 1 € (`Dinero.decimalesDePrecio`).
    static func redondear(_ valor: Decimal) -> Decimal {
        Dinero.redondearPrecio(valor)
    }

    private struct RespuestaBusqueda: Decodable {
        let quotes: [Cita]?

        struct Cita: Decodable {
            let symbol: String?
            let exchange: String?
            let quoteType: String?
            let longname: String?
            let shortname: String?
        }
    }

    private struct RespuestaGrafica: Decodable {
        let chart: Grafica

        struct Grafica: Decodable {
            let result: [Resultado]?
        }

        struct Resultado: Decodable {
            let meta: Meta
            let timestamp: [Double]?
            let indicators: Indicadores?
        }

        struct Meta: Decodable {
            let currency: String?
            let symbol: String?
            let regularMarketPrice: Double?
            let regularMarketTime: Double?
        }

        struct Indicadores: Decodable {
            let quote: [Serie]?
        }

        struct Serie: Decodable {
            let close: [Double?]?
        }
    }
}
