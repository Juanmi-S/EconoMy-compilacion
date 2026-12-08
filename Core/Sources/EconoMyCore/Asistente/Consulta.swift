import Foundation

// Emy, el asistente (PRD, ASI-1 a ASI-3). La pregunta se convierte en una `Consulta` (con
// Apple Intelligence o, sin ella, con reglas); el núcleo calcula la respuesta con las mismas
// funciones que el resto de la app y la redacta con plantillas. El modelo nunca pone cifras.

/// Qué quiere saber el usuario.
public enum TipoConsulta: String, Codable, Sendable, CaseIterable {
    /// Cuánto gastó en una categoría o en un comercio.
    case gasto
    /// En qué gasta más.
    case principales
    case ingresos
    case ahorro
    /// Cómo va un presupuesto o todos.
    case presupuesto
    /// Los pagos recurrentes de los próximos días.
    case recurrentes
    case patrimonio
    /// Un mes en pocas líneas.
    case resumen
    /// Dos periodos, dos comercios o dos categorías, uno frente al otro.
    case comparar
    /// En qué puede ahorrar, según las tendencias de los últimos meses.
    case consejos
    case saludo
    case agradecimiento
    /// Consejos de inversión y otros temas que no son sus cuentas.
    case fueraDeAlcance
    /// «Cuando digo el súper me refiero a Supermercado»: Emy aprende cómo llamas a las cosas.
    case aprender
    /// Lo que le han devuelto: importes a favor en categorías de gasto.
    case devoluciones
    case desconocida
}

/// Cómo responde Emy: lo elige el usuario. Las cifras son las mismas en las tres.
public enum VozEmy: String, Codable, Sendable, CaseIterable {
    case cercana, animadora, chispa

    public var nombre: String {
        switch self {
        case .cercana: "Cercana y tranquila"
        case .animadora: "Animadora"
        case .chispa: "Directa con chispa"
        }
    }
}

/// El gesto de Emy junto a cada respuesta.
public enum PoseEmy: String, Codable, Sendable, CaseIterable {
    case saluda, piensa, calcula, explica, celebra, encoge
}

/// De qué periodo habla la pregunta.
public enum PeriodoConsulta: Equatable, Codable, Sendable {
    case sinIndicar
    case mesActual
    case mesPasado
    /// Un mes por su número (1–12): el más reciente que ya ha empezado.
    case mes(Int)
    /// Este año, hasta hoy.
    case año
    /// Cualquier otro: un día, una semana, «en Navidad», «de agosto a noviembre», una media...
    /// `dicho` son las palabras que lo nombraron, para volver a contarlo otro día.
    case libre(Periodo, dicho: String? = nil)

    /// Los de siempre («este mes», «octubre», «este año») se guardan por su nombre; el resto,
    /// con sus fechas y cómo se dijo.
    public init(_ lectura: LectorDePeriodos.Lectura) {
        switch lectura.forma {
        case .mesActual: self = .mesActual
        case .mesPasado: self = .mesPasado
        case .mesPorNombre(let numero): self = .mes(numero)
        case .añoEnCurso: self = .año
        case .otra: self = .libre(lectura.periodo, dicho: lectura.dicho)
        }
    }

    /// El mismo periodo contado desde otro día. «Ayer», dicho la semana pasada, es el ayer de
    /// hoy: una pregunta de seguimiento no puede responder con la fecha vieja.
    public func alDia(hoy: Date, calendario: Calendar = .madrid) -> PeriodoConsulta {
        guard case .libre(_, let dicho?) = self,
              let lectura = LectorDePeriodos.leer(dicho, hoy: hoy, calendario: calendario).last
        else { return self }
        return PeriodoConsulta(lectura)
    }

    /// Los meses de los que habla, contando desde hoy. Sin indicar es el mes actual. Un periodo
    /// libre da los meses que toca, aunque sea en parte.
    public func rango(hoy: Date, calendario: Calendar = .madrid) -> RangoDeMeses {
        let actual = Mes(contiene: hoy, calendario: calendario)
        switch self {
        case .sinIndicar, .mesActual:
            return RangoDeMeses(mes: actual)
        case .mesPasado:
            return RangoDeMeses(mes: actual.anterior)
        case .mes(let numero):
            let numero = min(max(numero, 1), 12)
            let mes = Mes(año: numero > actual.numero ? actual.año - 1 : actual.año, numero: numero)
            return RangoDeMeses(mes: mes)
        case .año:
            return RangoDeMeses(inicio: Mes(año: actual.año, numero: 1), fin: actual)
        case .libre(let periodo, _):
            let inicio = Mes(contiene: periodo.desde, calendario: calendario)
            let fin = Mes(contiene: periodo.hasta.addingTimeInterval(-1), calendario: calendario)
            return RangoDeMeses(inicio: min(inicio, fin), fin: max(inicio, fin))
        }
    }

    /// Las fechas exactas y el nombre del periodo.
    public func periodo(hoy: Date, calendario: Calendar = .madrid) -> Periodo {
        let reloj = RelojDePeriodos(hoy: hoy, calendario: calendario)
        switch self {
        case .año: return reloj.año(reloj.mesActual.año)
        case .libre(let periodo, _): return periodo
        default:
            let rango = rango(hoy: hoy, calendario: calendario)
            return reloj.mes(rango.inicio)
        }
    }
}

/// Qué se compara.
public enum MedidaComparacion: String, Codable, Sendable, CaseIterable {
    case gasto, ingresos, ahorro
}

/// El otro lado de una comparación. Lo que no dice es igual que en el primero: «¿Gasto más en
/// Mercadona o en Carrefour?» solo cambia el comercio.
public struct LadoComparado: Equatable, Codable, Sendable {
    public var periodo: PeriodoConsulta
    public var categoria: String?
    public var comercio: String?

    public init(periodo: PeriodoConsulta = .sinIndicar, categoria: String? = nil, comercio: String? = nil) {
        self.periodo = periodo
        self.categoria = categoria
        self.comercio = comercio
    }
}

/// La pregunta ya entendida.
public struct Consulta: Equatable, Codable, Sendable {
    public var tipo: TipoConsulta
    public var periodo: PeriodoConsulta
    /// El nombre de una categoría del usuario, tal cual.
    public var categoria: String?
    /// El nombre de un comercio, tal cual sale en sus movimientos.
    public var comercio: String?
    /// Al aprender, cómo lo llama el usuario («el súper»).
    public var alias: String?
    /// Al comparar, el otro lado.
    public var frente: LadoComparado?
    /// Al comparar, qué se compara (gasto si no lo dice).
    public var medida: MedidaComparacion?
    /// Lo que nombra la pregunta y no es ni una categoría ni un comercio suyo («zapatos»),
    /// tal como lo escribió. Emy lo busca dentro de los nombres o dice que no lo encuentra.
    public var desconocido: String?

    public init(
        tipo: TipoConsulta, periodo: PeriodoConsulta = .sinIndicar, categoria: String? = nil,
        comercio: String? = nil, alias: String? = nil, frente: LadoComparado? = nil,
        medida: MedidaComparacion? = nil, desconocido: String? = nil
    ) {
        self.desconocido = desconocido
        self.tipo = tipo
        self.periodo = periodo
        self.categoria = categoria
        self.comercio = comercio
        self.alias = alias
        self.frente = frente
        self.medida = medida
    }

    /// La misma pregunta con sus periodos contados desde otro día (`PeriodoConsulta.alDia`).
    public func alDia(hoy: Date, calendario: Calendar = .madrid) -> Consulta {
        var copia = self
        copia.periodo = periodo.alDia(hoy: hoy, calendario: calendario)
        if let frente {
            copia.frente?.periodo = frente.periodo.alDia(hoy: hoy, calendario: calendario)
        }
        return copia
    }

    /// Una pregunta de seguimiento («¿y en septiembre?») hereda de la anterior lo que no dice.
    public func siguiendo(_ anterior: Consulta) -> Consulta {
        var resultado = anterior
        if periodo != .sinIndicar { resultado.periodo = periodo }
        if categoria != nil || comercio != nil || desconocido != nil {
            resultado.categoria = categoria
            resultado.comercio = comercio
            resultado.desconocido = desconocido
        }
        return resultado
    }
}

/// Nombres de los meses para las respuestas.
enum Meses {
    static let nombres = [
        "enero", "febrero", "marzo", "abril", "mayo", "junio",
        "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
    ]

    static let abreviados = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic"]

    static func nombre(_ mes: Mes) -> String { nombres[mes.numero - 1] }
}
