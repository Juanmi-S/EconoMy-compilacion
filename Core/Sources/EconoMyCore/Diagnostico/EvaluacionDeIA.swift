import Foundation

/// La evaluación de la IA (TRD): 100 comercios con la categoría que les toca, para medir en el
/// iPhone cuántos acierta y cuánto tarda. Los comercios son inventados, con el aspecto de los
/// de un extracto de tarjeta; no sale ninguno de los datos del usuario.
public enum EvaluacionDeIA {

    public struct Caso: Equatable, Hashable, Sendable {
        public let comercio: String
        public let importe: Decimal
        public let esperada: String
    }

    /// Lo que contestó la IA a un caso y lo que tardó.
    public struct Respuesta: Equatable, Sendable {
        public let caso: Caso
        public let sugerida: String?
        public let segundos: Double

        public init(caso: Caso, sugerida: String?, segundos: Double) {
            self.caso = caso
            self.sugerida = sugerida
            self.segundos = segundos
        }

        public var acierta: Bool { sugerida == caso.esperada }
    }

    public struct Resultado: Equatable, Sendable {
        public let total: Int
        public let aciertos: Int
        /// Casos en los que la IA no contestó nada.
        public let sinRespuesta: Int
        public let segundosDeMedia: Double
        public let segundosMaximos: Double
        public let fallos: [Respuesta]

        /// El porcentaje de aciertos, redondeado hacia abajo: un 84,9 % no llega al 85.
        public var porcentaje: Int { total == 0 ? 0 : aciertos * 100 / total }
        public var cumpleElAcierto: Bool { total > 0 && porcentaje >= EvaluacionDeIA.objetivoDeAcierto }
        public var cumpleElTiempo: Bool { total > 0 && segundosDeMedia < EvaluacionDeIA.objetivoDeSegundos }
    }

    /// TRD: al menos un 85 % de aciertos y menos de 2 s de media por sugerencia.
    public static let objetivoDeAcierto = 85
    public static let objetivoDeSegundos = 2.0

    public static func resultado(_ respuestas: [Respuesta]) -> Resultado {
        let tiempos = respuestas.map(\.segundos)
        return Resultado(
            total: respuestas.count,
            aciertos: respuestas.count(where: \.acierta),
            sinRespuesta: respuestas.count { $0.sugerida == nil },
            segundosDeMedia: tiempos.isEmpty ? 0 : tiempos.reduce(0, +) / Double(tiempos.count),
            segundosMaximos: tiempos.max() ?? 0,
            fallos: respuestas.filter { !$0.acierta })
    }

    /// La lista cerrada entre la que elige la IA: las categorías de gasto con las que arranca
    /// la app, no las del usuario.
    public static var categorias: [String] {
        Categoria.iniciales().filter { !$0.esIngreso }.map(\.nombre)
    }

    public static let casos: [Caso] = grupos.flatMap { grupo in
        grupo.comercios.map { Caso(comercio: $0, importe: grupo.importe, esperada: grupo.categoria) }
    }

    private static let grupos: [(categoria: String, importe: Decimal, comercios: [String])] = [
        ("Supermercado", Decimal(string: "42.35") ?? 42, [
            "SUPER LA PLAZA", "SUPERMERCADOS EL OLIVO", "FRUTERIA HNOS VEGA", "CARNICERIA EL ROBLE",
            "PESCADERIA MAR AZUL", "PANADERIA LA ESPIGA", "ALIMENTACION DON PEPE", "HIPER COSTA NORTE",
            "MERCADO CENTRAL PUESTO 14", "ULTRAMARINOS LA DESPENSA", "SUPERMERCADO ECONOMICO SL",
            "CHARCUTERIA LOS ARCOS",
        ]),
        ("Restaurantes", Decimal(string: "18.50") ?? 18, [
            "BAR CENTRAL", "RESTAURANTE LA PARRA", "PIZZERIA BELLA LUNA", "CAFETERIA EL PASEO",
            "HAMBURGUESERIA TRES ESQUINAS", "TABERNA EL RINCON", "SUSHI SAKURA NORTE", "CERVECERIA LA JARRA",
            "ASADOR CASA MANOLO", "KEBAB ESTAMBUL EXPRESS", "HELADERIA POLO SUR", "CHURRERIA LA ABUELA",
            "MESON LOS GIRASOLES", "ARROCERIA LA BARRACA",
        ]),
        ("Transporte", Decimal(string: "35.00") ?? 35, [
            "GASOLINERA EL CRUCE", "E.S. LOS PINOS CARBURANTES", "PARKING PLAZA MAYOR", "TAXI RADIO CENTRO",
            "AUTOPISTA DEL LEVANTE PEAJE", "METRO BILLETES ESTACION SUR", "AUTOBUSES URBANOS RECARGA",
            "TALLER MECANICO HNOS RUIZ", "ITV ESTACION NORTE", "NEUMATICOS LA RUEDA",
        ]),
        ("Salud", Decimal(string: "27.80") ?? 27, [
            "FARMACIA PLAZA MAYOR", "CLINICA DENTAL SONRISAS", "OPTICA BUENAVISTA", "FISIOTERAPIA ACTIVA",
            "CENTRO MEDICO LA SALUD", "PARAFARMACIA EL BOTIQUIN", "LABORATORIO ANALISIS CLINICOS",
            "PSICOLOGIA CENTRO AVANZA",
        ]),
        ("Ocio", Decimal(string: "22.00") ?? 22, [
            "CINES GRAN VIA SALA 4", "TEATRO PRINCIPAL TAQUILLA", "BOLERA STRIKE CITY", "ENTRADAS CONCIERTO ARENA",
            "MUSEO DE LA CIUDAD", "PARQUE DE ATRACCIONES TIVOLANDIA", "ESCAPE ROOM EL ENIGMA",
            "KARTING CIRCUITO SUR",
        ]),
        ("Compras", Decimal(string: "49.90") ?? 49, [
            "ZAPATERIA PASO FIRME", "MODA JOVEN BOUTIQUE", "FERRETERIA EL TORNILLO", "ELECTRODOMESTICOS HOGAR PLUS",
            "TIENDA DEPORTES OLIMPIA", "MUEBLES Y DECORACION NOGAL", "BAZAR ORIENTE", "PERFUMERIA AROMAS",
            "INFORMATICA BYTE STORE", "TIENDA ONLINE COMPRAFACIL", "BRICOLAJE MANITAS", "ROPA INFANTIL PEQUES",
        ]),
        ("Suscripciones", Decimal(string: "9.99") ?? 9, [
            "STREAMFLIX SUSCRIPCION MENSUAL", "MUSICA ILIMITADA PREMIUM", "NUBE ALMACENAMIENTO 200GB",
            "REVISTA DIGITAL CUOTA ANUAL", "TV EN DIRECTO FUTBOL PASE MENSUAL", "VIDEOJUEGOS ONLINE PASE MENSUAL",
            "PERIODICO EL DIARIO DIGITAL SUSCRIP", "ANTIVIRUS SEGURO RENOVACION ANUAL",
        ]),
        ("Viajes", Decimal(string: "120.00") ?? 120, [
            "HOTEL MIRADOR DEL MAR", "AEROLINEAS SOLAIRE BILLETE", "HOSTAL LA ESTACION",
            "ALQUILER COCHES RUTACAR AEROPUERTO", "AGENCIA DE VIAJES HORIZONTE", "APARTAMENTOS TURISTICOS LA CALA",
            "CAMPING LOS ALAMOS", "TREN ALTA VELOCIDAD BILLETE",
        ]),
        ("Suministros", Decimal(string: "64.20") ?? 64, [
            "ELECTRICA DEL NORTE FACTURA LUZ", "AGUAS MUNICIPALES RECIBO", "GAS CIUDAD SUMINISTRO",
            "FIBRA Y MOVIL TELECONECTA", "TELECOM DEL SUR FACTURA MOVIL", "ENERGIA VERDE COMERCIALIZADORA",
            "BUTANO REPARTO BOMBONA",
        ]),
        ("Educación", Decimal(string: "85.00") ?? 85, [
            "ACADEMIA DE IDIOMAS BABEL", "UNIVERSIDAD MATRICULA CURSO", "COLEGIO SAN MIGUEL CUOTA",
            "CURSOS ONLINE APRENDEMAS", "LIBROS DE TEXTO ESCOLAR",
        ]),
        ("Vivienda", Decimal(string: "650.00") ?? 650, [
            "ALQUILER PISO INMOBILIARIA CASANOVA", "COMUNIDAD DE PROPIETARIOS CUOTA", "SEGURO DE HOGAR PROTEGE CASA",
        ]),
        ("Regalos", Decimal(string: "30.00") ?? 30, [
            "FLORISTERIA EL JARDIN", "TIENDA DE REGALOS SORPRESA", "REGALOS Y DETALLES LA CAJITA",
        ]),
        ("Comisiones", Decimal(string: "3.00") ?? 3, [
            "COMISION MANTENIMIENTO CUENTA", "COMISION RETIRADA CAJERO",
        ]),
    ]
}
