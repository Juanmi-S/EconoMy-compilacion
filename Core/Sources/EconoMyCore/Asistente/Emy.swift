import Foundation

/// Todo lo que Emy necesita para responder. Solo lo personal: sin las cuentas compartidas.
public struct DatosEmy: Sendable {
    public var cuentas: [Cuenta]
    public var movimientos: [Movimiento]
    public var categorias: [Categoria]
    public var presupuestos: [Presupuesto]
    public var cartera: DatosCartera
    public var metas: [Meta]
    /// Lo que el usuario ha decidido sobre sus pagos recurrentes: Emy los cuenta como él los dejó.
    public var ajustesRecurrentes: [AjusteRecurrente]

    public init(
        cuentas: [Cuenta], movimientos: [Movimiento], categorias: [Categoria],
        presupuestos: [Presupuesto] = [], cartera: DatosCartera = .vacia, metas: [Meta] = [],
        ajustesRecurrentes: [AjusteRecurrente] = []
    ) {
        self.ajustesRecurrentes = ajustesRecurrentes
        self.cuentas = cuentas
        self.movimientos = movimientos
        self.categorias = categorias
        self.presupuestos = presupuestos
        self.cartera = cartera
        self.metas = metas
    }
}

/// Una barra en la respuesta: una categoría o un presupuesto con su cifra.
public struct BarraRespuesta: Equatable, Codable, Sendable {
    public let titulo: String
    public let valor: String
    public let fraccion: Decimal
    public let categoriaID: UUID?
}

/// Un pago en la respuesta (los recurrentes de la semana).
public struct FilaRespuesta: Equatable, Codable, Sendable {
    public let titulo: String
    public let fecha: Date
    public let importe: Decimal
    public let categoriaID: UUID?
}

/// A dónde lleva el enlace de la respuesta (ASI-1: los movimientos que forman la cifra).
public enum EnlaceRespuesta: Hashable, Codable, Sendable {
    case movimientos(titulo: String, categoriaID: UUID?, comercio: String?, rango: RangoDeMeses)
    case presupuestos(titulo: String)
    case recurrentes(titulo: String)
    /// Las transacciones de uno o varios apartados (los dos lados de una comparación).
    case transacciones(titulo: String, apartados: [ApartadoEnlace])
}

/// Un apartado de la pantalla de transacciones de una respuesta: unas fechas y, si acaso, una
/// categoría (con sus subcategorías) o un comercio.
public struct ApartadoEnlace: Hashable, Codable, Sendable {
    public let titulo: String
    public let categoriaID: UUID?
    public let comercio: String?
    public let desde: Date
    public let hasta: Date
    /// Sin categoría ni comercio: los ingresos en vez de los gastos.
    public let ingresos: Bool

    public init(titulo: String, categoriaID: UUID?, comercio: String?, desde: Date, hasta: Date, ingresos: Bool = false) {
        self.titulo = titulo
        self.categoriaID = categoriaID
        self.comercio = comercio
        self.desde = desde
        self.hasta = hasta
        self.ingresos = ingresos
    }
}

/// Un punto con su propio enlace: un consejo.
public struct PuntoRespuesta: Equatable, Codable, Sendable {
    /// Con `**` para la negrita (ver `Negritas`).
    public let texto: String
    public let enlace: EnlaceRespuesta?
    /// Algo que va bien, no un aviso.
    public let positivo: Bool
}

/// Se guarda en JSON en el iPhone para volver a la conversación.
public struct RespuestaEmy: Equatable, Codable, Sendable {
    /// Las cifras importantes van entre `**` (negrita). No es Markdown: ver `Negritas`.
    public var texto: String
    /// Puntos de una lista (el resumen del mes).
    public var lineas: [String] = []
    public var barras: [BarraRespuesta] = []
    public var filas: [FilaRespuesta] = []
    /// Consejos, cada uno con su enlace.
    public var puntos: [PuntoRespuesta]?
    public var enlace: EnlaceRespuesta?
    /// De dónde salen las cifras.
    public var fuente: String?
    /// Preguntas para seguir.
    public var sugerencias: [String] = []
    /// La consulta respondida, para entender la siguiente pregunta («¿y en septiembre?»).
    public var consulta: Consulta
    /// El gesto de Emy junto a la respuesta.
    public var pose: PoseEmy = .explica

    /// Para Siri: sin negritas y con la lista seguida.
    public var textoHablado: String {
        ([texto] + lineas + (puntos ?? []).map(\.texto)).map(Negritas.plano).joined(separator: " ")
    }

    /// Una respuesta con solo su texto y su lista: para las pruebas de fuera del núcleo.
    public static func sencilla(_ texto: String, lineas: [String] = [], consulta: Consulta) -> RespuestaEmy {
        RespuestaEmy(texto: texto, lineas: lineas, consulta: consulta)
    }
}

public enum Emy {

    /// Preguntas de ejemplo para empezar, con la categoría donde más se gastó el mes pasado.
    public static func sugerenciasIniciales(datos: DatosEmy, hoy: Date, calendario: Calendar = .madrid) -> [String] {
        let pasado = Mes(contiene: hoy, calendario: calendario).anterior
        let principal = Informes.gastosPorCategoria(
            en: RangoDeMeses(mes: pasado), movimientos: datos.movimientos, categorias: datos.categorias,
            calendario: calendario)
            .compactMap { gasto in datos.categorias.first { $0.id == gasto.categoriaID } }
            .first { $0.grupo != .ahorro }
        var lista: [String] = []
        if let principal {
            lista.append("¿Cuánto gasté en \(principal.nombre.lowercased()) en \(Meses.nombre(pasado))?")
        }
        lista += ["¿En qué puedo ahorrar?", "Compara \(Meses.nombre(pasado)) con \(Meses.nombre(pasado.anterior))"]
        if !datos.presupuestos.isEmpty { lista.append("¿Cómo voy con los presupuestos?") }
        lista += ["¿Qué pagos recurrentes tengo esta semana?", "Resume \(Meses.nombre(pasado))", "¿En qué gasto más?"]
        return lista
    }

    public static func responder(
        _ consulta: Consulta, datos: DatosEmy, hoy: Date, voz: VozEmy = .cercana, calendario: Calendar = .madrid
    ) -> RespuestaEmy {
        let contexto = Contexto(datos: datos, hoy: hoy, calendario: calendario, voz: voz)
        switch consulta.tipo {
        case .gasto: return contexto.gasto(consulta)
        case .principales: return contexto.principales(consulta)
        case .ingresos: return contexto.ingresos(consulta)
        case .ahorro: return contexto.ahorro(consulta)
        case .presupuesto: return contexto.presupuesto(consulta)
        case .recurrentes: return contexto.recurrentes(consulta)
        case .patrimonio: return contexto.patrimonio(consulta)
        case .resumen: return contexto.resumen(consulta)
        case .comparar: return contexto.comparar(consulta)
        case .consejos: return contexto.consejos(consulta)
        case .aprender: return contexto.aprender(consulta)
        case .devoluciones: return contexto.devoluciones(consulta)
        case .saludo:
            let texto = switch voz {
            case .cercana: "¡Hola! Soy Emy. Cuéntame qué quieres saber de tu dinero y lo miramos juntos."
            case .animadora: "¡Hola! Soy Emy. Me encanta ver cómo cuidas tu dinero. ¿Qué miramos hoy?"
            case .chispa: "Hola, soy Emy. Pregunta lo que quieras, que para eso estoy."
            }
            return RespuestaEmy(
                texto: texto,
                sugerencias: Array(sugerenciasIniciales(datos: datos, hoy: hoy, calendario: calendario).prefix(3)),
                consulta: consulta, pose: .saluda)
        case .agradecimiento:
            let texto = switch voz {
            case .cercana: "¡A ti! Aquí me tienes para lo que necesites."
            case .animadora: "¡Con mucho gusto! Cuando quieras, seguimos."
            case .chispa: "Nada, cuando quieras."
            }
            return RespuestaEmy(texto: texto, consulta: consulta, pose: .saluda)
        case .fueraDeAlcance:
            let texto = switch voz {
            case .cercana: "En inversiones prefiero no aconsejarte; para eso, mejor un profesional. Lo que sí puedo es contarte cuánto ahorras o en qué se te va el dinero."
            case .animadora: "Invertir es cosa de profesionales y ahí no me meto. Con tu ahorro te ayudo con mucho gusto."
            case .chispa: "Para invertir, mejor alguien con título. Yo me quedo con tus gastos y tu ahorro."
            }
            return RespuestaEmy(
                texto: texto, sugerencias: ["¿Cuánto he ahorrado este año?", "¿En qué gasto más?"],
                consulta: consulta, pose: .encoge)
        case .desconocida:
            let texto = switch voz {
            case .cercana: "Perdona, no te he entendido. ¿Me lo preguntas de otra forma? Por ejemplo: «¿Cuánto gasté en el súper este mes?»."
            case .animadora: "Esa se me ha escapado. ¿Probamos con algo como «¿Cuánto gasté en el súper este mes?»?"
            case .chispa: "Esa no la he pillado. Prueba con algo como «¿Cuánto gasté en el súper?»."
            }
            return RespuestaEmy(
                texto: texto,
                sugerencias: Array(sugerenciasIniciales(datos: datos, hoy: hoy, calendario: calendario).prefix(3)),
                consulta: consulta, pose: .encoge)
        }
    }

    /// El resumen de un mes cerrado (PRD, ASI-2): lo que subió, lo que bajó y las novedades.
    /// Sus líneas son también los hechos que Apple Intelligence puede redactar; el texto que
    /// devuelva el modelo solo vale si pasa `ValidadorDeCifras`.
    public static func resumenDelMes(_ mes: Mes, datos: DatosEmy, hoy: Date, calendario: Calendar = .madrid) -> RespuestaEmy {
        Contexto(datos: datos, hoy: hoy, calendario: calendario)
            .resumen(Consulta(tipo: .resumen, periodo: .mes(mes.numero)), mesFijo: mes)
    }
}

/// Los cálculos y las plantillas, con los datos y el día de hoy a mano. Las comparaciones y
/// los consejos están en sus propios archivos.
struct Contexto {
    let datos: DatosEmy
    let hoy: Date
    let calendario: Calendar
    var voz: VozEmy = .cercana
    /// Lo que se calcula una sola vez por respuesta.
    let memoria = MemoriaDeContexto()

    var mesActual: Mes { Mes(contiene: hoy, calendario: calendario) }
    var reloj: RelojDePeriodos { RelojDePeriodos(hoy: hoy, calendario: calendario) }

    /// El primer mes con movimientos: antes no tiene sentido comparar.
    var primerMes: Mes? { primerDato.map { Mes(contiene: $0, calendario: calendario) } }

    // MARK: Plantillas

    func gasto(_ consulta: Consulta) -> RespuestaEmy {
        let categoria = buscarCategoria(consulta.categoria)
        guard categoria != nil || consulta.comercio != nil else {
            if let desconocido = consulta.desconocido { return sinEncontrar(consulta, desconocido) }
            var principal = consulta
            principal.tipo = .principales
            return principales(principal)
        }
        if case .libre(let periodo, _) = consulta.periodo {
            return gastoEnPeriodo(consulta, periodo: periodo, sujeto: Sujeto(categoria: categoria, comercio: categoria == nil ? consulta.comercio : nil))
        }
        let rango = consulta.periodo.rango(hoy: hoy, calendario: calendario)
        let nombre = categoria?.nombre ?? consulta.comercio ?? ""
        let actual = gastado(en: rango, categoria: categoria, comercio: consulta.comercio)
        let periodo = textoPeriodo(rango)

        let pagos = actual.pagos == 1 ? "1 pago" : "\(actual.pagos) pagos"
        var texto = actual.pagos == 0
            ? "\(mayuscula(periodo)) no tienes gastos en \(nombre)."
            : voz == .chispa
                ? "\(nombre) \(periodo): **\(dinero(actual.total))**, en \(pagos)."
                : "\(mayuscula(periodo)) gastaste **\(dinero(actual.total))** en \(nombre), en \(pagos)."
        var pose = PoseEmy.explica
        if let anterior = mesAnterior(de: rango) {
            let mismoDia: Int? = rango.inicio == mesActual ? calendario.component(.day, from: hoy) : nil
            let antes = gastado(en: RangoDeMeses(mes: anterior), categoria: categoria, comercio: consulta.comercio, hastaDia: mismoDia)
            if antes.total > 0 && actual.pagos > 0 {
                let referencia = mismoDia == nil ? "en \(Meses.nombre(anterior))" : "a estas alturas de \(Meses.nombre(anterior))"
                let diferencia = actual.total - antes.total
                let comparacion = "\(dinero(abs(diferencia))) \(diferencia > 0 ? "más" : "menos") que \(referencia)."
                texto += diferencia == 0 ? " Igual que \(referencia)."
                    : voz == .chispa ? " \(comparacion)" : " Son \(comparacion)"
                if diferencia < 0 {
                    pose = .celebra
                    if voz == .animadora { texto += " ¡Bien hecho!" }
                }
            }
        }

        var sugerencias: [String] = []
        if let anterior = mesAnterior(de: rango) { sugerencias.append("¿Y en \(Meses.nombre(anterior))?") }
        if let categoria, datos.presupuestos.contains(where: { $0.categoriaID == categoria.id }) {
            sugerencias.append("¿Cuánto me queda de \(categoria.nombre.lowercased())?")
        }
        return RespuestaEmy(
            texto: texto,
            enlace: actual.pagos == 0 ? nil : .movimientos(
                titulo: actual.pagos == 1 ? "Ver el pago" : "Ver los \(actual.pagos) pagos",
                categoriaID: categoria?.id, comercio: categoria == nil ? consulta.comercio : nil, rango: rango),
            fuente: fuente(rango),
            sugerencias: sugerencias,
            consulta: Consulta(tipo: .gasto, periodo: consulta.periodo, categoria: categoria?.nombre,
                               comercio: categoria == nil ? consulta.comercio : nil),
            pose: pose)
    }

    func principales(_ consulta: Consulta) -> RespuestaEmy {
        if case .libre(let periodo, _) = consulta.periodo { return principalesEnPeriodo(consulta, periodo: periodo) }
        let rango = consulta.periodo.rango(hoy: hoy, calendario: calendario)
        let periodo = textoPeriodo(rango)
        let total = Informes.resumen(de: rango, movimientos: datos.movimientos, categorias: datos.categorias, calendario: calendario).gastos
        let porCategoria = Informes.gastosPorCategoria(
            en: rango, movimientos: datos.movimientos, categorias: datos.categorias, calendario: calendario)
        var sugerencias: [String] = []
        if let anterior = mesAnterior(de: rango) { sugerencias.append("¿Y en \(Meses.nombre(anterior))?") }
        guard let primero = porCategoria.first, total > 0 else {
            return RespuestaEmy(texto: "\(mayuscula(periodo)) aún no tienes gastos.", sugerencias: sugerencias, consulta: consulta)
        }
        let nombre = { (id: UUID?) in datos.categorias.first { $0.id == id }?.nombre ?? "Sin categoría" }
        return RespuestaEmy(
            texto: "\(mayuscula(periodo)) gastaste **\(dinero(total))**. Donde más: **\(nombre(primero.categoriaID))**, el \(porcentaje(primero.total / total)) del total.",
            barras: porCategoria.prefix(3).map { gasto in
                BarraRespuesta(titulo: nombre(gasto.categoriaID), valor: dinero(gasto.total),
                               fraccion: gasto.total / primero.total, categoriaID: gasto.categoriaID)
            },
            fuente: fuente(rango),
            sugerencias: sugerencias,
            consulta: consulta)
    }

    func ingresos(_ consulta: Consulta) -> RespuestaEmy {
        if case .libre(let periodo, _) = consulta.periodo { return ingresosOAhorroEnPeriodo(consulta, periodo: periodo, ahorro: false) }
        let rango = consulta.periodo.rango(hoy: hoy, calendario: calendario)
        let resumen = Informes.resumen(de: rango, movimientos: datos.movimientos, categorias: datos.categorias, calendario: calendario)
        let enCurso = rango.fin == mesActual
        var sugerencias: [String] = []
        if let anterior = mesAnterior(de: rango) { sugerencias.append("¿Y en \(Meses.nombre(anterior))?") }
        return RespuestaEmy(
            texto: "\(mayuscula(textoPeriodo(rango))) \(enCurso ? "llevas ingresados" : "ingresaste") **\(dinero(resumen.ingresos))**.",
            fuente: fuente(rango), sugerencias: sugerencias, consulta: consulta)
    }

    func ahorro(_ consulta: Consulta) -> RespuestaEmy {
        if case .libre(let periodo, _) = consulta.periodo { return ingresosOAhorroEnPeriodo(consulta, periodo: periodo, ahorro: true) }
        let rango = consulta.periodo.rango(hoy: hoy, calendario: calendario)
        let periodo = textoPeriodo(rango)
        let resumen = Informes.resumen(de: rango, movimientos: datos.movimientos, categorias: datos.categorias, calendario: calendario)
        var sugerencias: [String] = []
        let anterior = mesAnterior(de: rango)
        if let anterior { sugerencias.append("¿Y en \(Meses.nombre(anterior))?") }
        guard resumen.ingresos > 0, let tasa = resumen.tasaDeAhorro else {
            return RespuestaEmy(
                texto: "\(mayuscula(periodo)) no hay ingresos, así que no hay ahorro que calcular.",
                sugerencias: sugerencias, consulta: consulta)
        }
        let enCurso = rango.fin == mesActual
        var texto = "\(mayuscula(periodo)) \(enCurso ? "llevas ahorrados" : "ahorraste") **\(dinero(resumen.ahorro))**, el \(porcentaje(tasa)) de lo que ingresaste."
        if rango.numeroDeMeses == 1 && enCurso && calendario.component(.day, from: hoy) <= 7 {
            texto += " El mes acaba de empezar: lo normal es que baje con los gastos que vienen."
        } else if let anterior,
                  let tasaAnterior = Informes.resumen(
                    de: RangoDeMeses(mes: anterior), movimientos: datos.movimientos,
                    categorias: datos.categorias, calendario: calendario).tasaDeAhorro {
            if tasa >= tasaAnterior {
                texto += " Mejor que en \(Meses.nombre(anterior)) (\(porcentaje(tasaAnterior)))."
                switch voz {
                case .cercana: texto = "¡Buen mes! " + texto
                case .animadora: texto = "¡Enhorabuena! " + texto + " Así se hace."
                case .chispa: texto += " Eso es tener las cuentas claras."
                }
                return RespuestaEmy(texto: texto, fuente: fuente(rango), sugerencias: sugerencias, consulta: consulta, pose: .celebra)
            }
            texto += " En \(Meses.nombre(anterior)) fue el \(porcentaje(tasaAnterior))."
        }
        return RespuestaEmy(texto: texto, fuente: fuente(rango), sugerencias: sugerencias, consulta: consulta)
    }

    func presupuesto(_ consulta: Consulta) -> RespuestaEmy {
        // Un presupuesto se mira como mucho en el mes en curso: «en 2026», preguntado en junio de
        // 2026, llega hasta diciembre, y de un mes que no ha empezado no hay nada que contar.
        let pedido = consulta.periodo.rango(hoy: hoy, calendario: calendario).fin
        let mes = min(pedido, mesActual)
        let enCurso = mes == mesActual
        let referencia = enCurso ? "este mes" : "en \(Meses.nombre(mes))"
        let estados = Presupuestos.estado(
            de: datos.presupuestos, mes: mes, movimientos: datos.movimientos, categorias: datos.categorias,
            hoy: hoy, calendario: calendario)
            .sorted { $0.fraccion > $1.fraccion }
        let sugerencias = enCurso ? ["¿Y en \(Meses.nombre(mes.anterior))?"] : []
        let nombre = { (id: UUID) in datos.categorias.first { $0.id == id }?.nombre ?? "Categoría borrada" }
        let barra = { (estado: EstadoPresupuesto) in
            BarraRespuesta(titulo: nombre(estado.presupuesto.categoriaID), valor: "\(estado.porcentaje)\u{00A0}%",
                           fraccion: estado.fraccion, categoriaID: estado.presupuesto.categoriaID)
        }

        if let categoria = buscarCategoria(consulta.categoria) {
            let respondida = Consulta(tipo: .presupuesto, periodo: consulta.periodo, categoria: categoria.nombre)
            guard let estado = estados.first(where: { $0.presupuesto.categoriaID == categoria.id }) else {
                return RespuestaEmy(
                    texto: "No tienes presupuesto para \(categoria.nombre). Puedes crearlo en Inicio, en Presupuestos.",
                    enlace: .presupuestos(titulo: "Ver presupuestos"), consulta: respondida)
            }
            let texto: String
            if estado.alcanza(100) {
                let cifras = "\(dinero(estado.gastado)) de \(dinero(estado.limite)) \(referencia)."
                switch voz {
                case .cercana:
                    texto = "\(categoria.nombre) \(enCurso ? "ha llegado" : "llegó") a su límite: \(cifras)"
                        + (enCurso ? " No pasa nada; si quieres, miramos cómo va el resto." : "")
                case .animadora:
                    texto = "\(categoria.nombre) \(enCurso ? "ha llegado" : "llegó") a su límite: \(cifras)"
                        + (enCurso ? " El mes que viene lo cuadras, seguro." : "")
                case .chispa:
                    texto = "\(categoria.nombre) \(enCurso ? "ya tocó" : "tocó") techo: \(cifras)"
                        + (enCurso ? " El día 1 se reinicia el marcador." : "")
                }
            } else if enCurso {
                let ultimoDia = calendario.range(of: .day, in: .month, for: mes.inicio(calendario: calendario))?.count ?? 30
                let porDia = estado.porDia.map { ": \(dinero($0)) al día hasta el \(ultimoDia)" } ?? ""
                texto = "Te quedan **\(dinero(estado.restante))** de \(categoria.nombre) este mes\(porDia)."
            } else {
                texto = "En \(Meses.nombre(mes)) sobraron **\(dinero(estado.restante))** de \(categoria.nombre)."
            }
            return RespuestaEmy(texto: texto, barras: [barra(estado)], sugerencias: sugerencias, consulta: respondida)
        }

        guard !estados.isEmpty else {
            return RespuestaEmy(
                texto: "Aún no tienes presupuestos. Ponle un límite al mes a una categoría en Inicio, en Presupuestos.",
                enlace: .presupuestos(titulo: "Ver presupuestos"), consulta: consulta)
        }
        let pasados = estados.filter { $0.alcanza(100) }
        let cerca = estados.filter { $0.nivel != .holgado }.count
        let texto: String
        if !pasados.isEmpty {
            let nombres = lista(pasados.map { nombre($0.presupuesto.categoriaID) })
            let verbo = pasados.count > 1 ? (enCurso ? "han superado" : "superaron") : (enCurso ? "ha superado" : "superó")
            texto = "\(nombres) \(verbo) su límite \(referencia): \(pasados.map { "\(dinero($0.gastado - $0.limite)) de más" }.joined(separator: ", "))."
        } else if cerca > 0 {
            texto = "\(cerca) de \(Plural.de(estados.count, "presupuesto", "presupuestos")) \(cerca == 1 ? "pasa" : "pasan") del 80 % \(referencia)."
        } else {
            texto = "Vas bien: ninguno de tus \(estados.count == 1 ? "presupuestos" : "\(estados.count) presupuestos") pasa del 80 % \(referencia)."
        }
        return RespuestaEmy(
            texto: texto, barras: estados.map(barra), enlace: .presupuestos(titulo: "Ver presupuestos"),
            sugerencias: sugerencias, consulta: consulta)
    }

    func aprender(_ consulta: Consulta) -> RespuestaEmy {
        guard let alias = consulta.alias, let destino = consulta.categoria ?? consulta.comercio else {
            return RespuestaEmy(
                texto: "No encuentro esa categoría ni ese comercio en tus cuentas. Dímelo con el nombre tal como sale en la app.",
                consulta: consulta, pose: .encoge)
        }
        let texto = switch voz {
        case .cercana: "Apuntado: cuando digas «\(alias)», entenderé \(destino)."
        case .animadora: "¡Apuntado! Cuando digas «\(alias)», entenderé \(destino)."
        case .chispa: "Hecho: «\(alias)» es \(destino)."
        }
        return RespuestaEmy(texto: texto, consulta: consulta, pose: .celebra)
    }

    func recurrentes(_ consulta: Consulta) -> RespuestaEmy {
        let todos = recurrentes(al: hoy)
        let semana = DetectorDeRecurrentes.proximos(todos, hoy: hoy, dias: 7, calendario: calendario).filter { !$0.esIngreso }
        let enlace = EnlaceRespuesta.recurrentes(titulo: "Ver pagos recurrentes")
        guard !semana.isEmpty else {
            return RespuestaEmy(texto: "Esta semana no tienes pagos recurrentes.", enlace: enlace, consulta: consulta)
        }
        let total = semana.reduce(Decimal(0)) { $0 - $1.importe }
        return RespuestaEmy(
            texto: "Esta semana \(semana.count == 1 ? "se cobra 1 pago recurrente" : "se cobran \(semana.count) pagos recurrentes"): **\(dinero(total))** en total.",
            filas: semana.map { FilaRespuesta(titulo: $0.comercio, fecha: $0.proximaFecha, importe: $0.importe, categoriaID: $0.categoriaID) },
            enlace: enlace, consulta: consulta)
    }

    func patrimonio(_ consulta: Consulta) -> RespuestaEmy {
        let ahora = Saldos.patrimonioNeto(
            cuentas: datos.cuentas, movimientos: datos.movimientos, cartera: datos.cartera, al: hoy, calendario: calendario)
        var texto = "Tu patrimonio neto es **\(dinero(ahora))**."
        if let haceTres = calendario.date(byAdding: .month, value: -3, to: hoy),
           let primerMes, Mes(contiene: haceTres, calendario: calendario) >= primerMes {
            let antes = Saldos.patrimonioNeto(
                cuentas: datos.cuentas, movimientos: datos.movimientos, cartera: datos.cartera, al: haceTres, calendario: calendario)
            let diferencia = ahora - antes
            texto += diferencia >= 0
                ? " Ha crecido \(dinero(diferencia)) en los últimos tres meses."
                : " Ha bajado \(dinero(-diferencia)) en los últimos tres meses."
        }
        return RespuestaEmy(texto: texto, fuente: "Suma de tus cuentas y tus inversiones, sin la compartida.", consulta: consulta)
    }

    func resumen(_ consulta: Consulta, mesFijo: Mes? = nil) -> RespuestaEmy {
        let pedido = consulta.periodo.rango(hoy: hoy, calendario: calendario).fin
        let mes = mesFijo ?? (pedido < mesActual ? pedido : mesActual.anterior)
        let anterior = mes.anterior
        let finDelMes = mes.siguiente.inicio(calendario: calendario).addingTimeInterval(-1)
        let estemes = Informes.resumen(de: RangoDeMeses(mes: mes), movimientos: datos.movimientos, categorias: datos.categorias, calendario: calendario)
        let antes = Informes.resumen(de: RangoDeMeses(mes: anterior), movimientos: datos.movimientos, categorias: datos.categorias, calendario: calendario)
        let hayAnterior = primerMes.map { anterior >= $0 } ?? false

        var lineas: [String] = []
        let diferencia = estemes.gastos - antes.gastos
        lineas.append(hayAnterior && antes.gastos > 0
            ? "Gastaste **\(dinero(estemes.gastos))**, \(dinero(abs(diferencia))) \(diferencia > 0 ? "más" : "menos") que en \(Meses.nombre(anterior))."
            : "Gastaste **\(dinero(estemes.gastos))**.")

        if hayAnterior {
            let porCategoria = { (mes: Mes) in
                Dictionary(Informes.gastosPorCategoria(
                    en: RangoDeMeses(mes: mes), movimientos: datos.movimientos, categorias: datos.categorias,
                    calendario: calendario).map { ($0.categoriaID, $0.total) }, uniquingKeysWith: +)
            }
            let ahora = porCategoria(mes)
            let entonces = porCategoria(anterior)
            // En pasos y con tipos: en una sola cadena, Swift 6.2 no termina de comprobar los tipos.
            let ids: Set<UUID?> = Set(ahora.keys).union(entonces.keys)
            var cambios: [(id: UUID?, cambio: Decimal)] = []
            for id in ids where id != nil {
                let actual: Decimal = ahora[id] ?? 0
                let previo: Decimal = entonces[id] ?? 0
                let cambio: Decimal = actual - previo
                if cambio != 0 { cambios.append((id: id, cambio: cambio)) }
            }
            cambios.sort { $0.cambio > $1.cambio }
            let nombre = { (id: UUID?) in datos.categorias.first { $0.id == id }?.nombre ?? "Sin categoría" }
            var partes: [String] = []
            if let sube = cambios.first, sube.cambio > 0 { partes.append("Subió \(nombre(sube.id)) (+\(dinero(sube.cambio)))") }
            if let baja = cambios.last, baja.cambio < 0 {
                partes.append("\(partes.isEmpty ? "Bajó" : "bajó") \(nombre(baja.id)) (−\(dinero(-baja.cambio)))")
            }
            if !partes.isEmpty { lineas.append(partes.joined(separator: " y ") + ".") }
        }

        if let tasa = estemes.tasaDeAhorro {
            let mejor = hayAnterior && (antes.tasaDeAhorro.map { tasa > $0 } ?? false)
            lineas.append("Ahorraste el \(porcentaje(tasa)) de lo que ingresaste\(mejor ? ", mejor que en \(Meses.nombre(anterior))" : "").")
        }

        let estados = Presupuestos.estado(
            de: datos.presupuestos, mes: mes, movimientos: datos.movimientos, categorias: datos.categorias,
            hoy: hoy, calendario: calendario)
        for estado in estados where estado.restante < 0 {
            let nombre = datos.categorias.first { $0.id == estado.presupuesto.categoriaID }?.nombre ?? "Una categoría"
            lineas.append("\(nombre) superó su presupuesto en \(dinero(-estado.restante)).")
        }

        // Novedades: pagos recurrentes que aparecieron este mes y metas conseguidas.
        let nuevos = recurrentes(al: min(hoy, finDelMes))
            .filter { !$0.esIngreso && $0.ocurrencias == 3 && mes.contiene($0.ultimaFecha, calendario: calendario) }
        for recurrente in nuevos {
            lineas.append("Nuevo pago recurrente: \(recurrente.comercio), \(dinero(-recurrente.importe)) \(recurrente.periodicidad == .mensual ? "al mes" : "cada vez").")
        }
        let finAnterior = mes.inicio(calendario: calendario).addingTimeInterval(-1)
        for meta in datos.metas {
            guard let cuenta = datos.cuentas.first(where: { $0.id == meta.cuentaID }) else { continue }
            let saldo = { (fecha: Date) in
                Saldos.saldo(de: cuenta, movimientos: datos.movimientos, cartera: datos.cartera, al: fecha, calendario: calendario)
            }
            if saldo(finDelMes) >= meta.objetivo && saldo(finAnterior) < meta.objetivo {
                lineas.append("Conseguiste tu meta «\(meta.nombre)»: \(dinero(meta.objetivo)).")
            }
        }

        // Un consejo, solo en el resumen del mes que acaba de cerrar.
        let completos = mesesCompletos
        if mes == mesActual.anterior, completos.count >= 3,
           let consejo = listaDeConsejos(sujeto: Sujeto(), meses: completos).first(where: { !$0.positivo }) {
            lineas.append("Un consejo: \(consejo.corto)")
        }

        return RespuestaEmy(
            texto: "**\(mayuscula(Meses.nombre(mes))), en pocas líneas**",
            lineas: lineas,
            fuente: "Las cifras las calcula la app con tus transacciones.",
            sugerencias: ["¿En qué puedo ahorrar?", "¿En qué gasto más?"],
            consulta: Consulta(tipo: .resumen, periodo: .mes(mes.numero)))
    }

    // MARK: Cálculos

    func buscarCategoria(_ nombre: String?) -> Categoria? {
        guard let nombre else { return nil }
        let plegado = Texto.plegado(nombre)
        return datos.categorias.first { Texto.plegado($0.nombre) == plegado }
    }

    /// Lo gastado en una categoría (con sus subcategorías) o en un comercio. Las devoluciones
    /// restan. `hastaDia` corta cada mes en ese día, para comparar «a estas alturas».
    func gastado(en rango: RangoDeMeses, categoria: Categoria?, comercio: String?, hastaDia: Int? = nil) -> (total: Decimal, pagos: Int) {
        let deGasto = categoriasDeGasto
        let hijas = Set(datos.categorias.filter { $0.padreID == categoria?.id && categoria != nil }.map(\.id))
        let limites = rango.limites(calendario: calendario)
        let comercioPlegado = comercio.map(Texto.plegado)
        var total = Decimal(0)
        var pagos = 0
        for movimiento in movimientos(desde: limites.desde, hasta: limites.hasta) {
            if let hastaDia, calendario.component(.day, from: movimiento.fecha) > hastaDia { continue }
            if let categoria {
                guard let id = movimiento.categoriaID, id == categoria.id || hijas.contains(id) else { continue }
            } else if let comercioPlegado {
                guard plegado(movimiento.comercio) == comercioPlegado
                        || plegado(movimiento.conceptoOriginal) == comercioPlegado else { continue }
            }
            guard let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto) else { continue }
            total += aporte
            if aporte > 0 { pagos += 1 }
        }
        return (total, pagos)
    }

    /// El mes anterior a un rango de un mes, si hay datos de él.
    func mesAnterior(de rango: RangoDeMeses) -> Mes? {
        guard rango.numeroDeMeses == 1, let primerMes, rango.inicio.anterior >= primerMes else { return nil }
        return rango.inicio.anterior
    }

    // MARK: Textos

    func textoPeriodo(_ rango: RangoDeMeses) -> String {
        if rango.numeroDeMeses == 1 {
            if rango.inicio == mesActual { return "este mes" }
            return rango.inicio.año == mesActual.año
                ? "en \(Meses.nombre(rango.inicio))"
                : "en \(Meses.nombre(rango.inicio)) de \(rango.inicio.año)"
        }
        if rango.fin == mesActual && rango.inicio == Mes(año: mesActual.año, numero: 1) { return "este año" }
        return "de \(Meses.nombre(rango.inicio)) a \(Meses.nombre(rango.fin))"
    }

    func fuente(_ rango: RangoDeMeses) -> String {
        let periodo = textoPeriodo(rango)
        let de = periodo.hasPrefix("en ") ? "de " + periodo.dropFirst(3) : periodo.hasPrefix("este") ? "de " + periodo : periodo
        return "Calculado por la app con tus transacciones \(de)."
    }

    func dinero(_ importe: Decimal) -> String { Dinero.formatear(importe) }

    /// "22 %", con espacio fijo.
    func porcentaje(_ fraccion: Decimal) -> String {
        let valor = NSDecimalNumber(decimal: Cartera.redondear(fraccion * 100, decimales: 0)).intValue
        return "\(valor)\u{00A0}%"
    }

    func mayuscula(_ texto: String) -> String { texto.prefix(1).uppercased() + texto.dropFirst() }

    /// "A, B y C".
    func lista(_ nombres: [String]) -> String {
        guard nombres.count > 1, let ultimo = nombres.last else { return nombres.first ?? "" }
        return nombres.dropLast().joined(separator: ", ") + " y " + ultimo
    }
}

/// Comprueba que un texto redactado por el modelo no se inventa ninguna cifra: todas las que
/// aparecen tienen que estar en los hechos que se le dieron.
public enum ValidadorDeCifras {

    /// Las cifras de un texto en formato español, como números: "1.234,50 €" → 1234.5.
    public static func cifras(en texto: String) -> [Decimal] {
        var resultado: [Decimal] = []
        var actual = ""
        func cerrar() {
            let limpio = actual.trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
            if !limpio.isEmpty {
                // El punto es de miles solo con grupos de tres cifras («1.250,00», «12.500»); en
                // «12.50» o «2.5» es un decimal escrito a la inglesa y es otra cifra («1.250»).
                let esDeMiles = limpio.wholeMatch(of: /[1-9]\d{0,2}(\.\d{3})+(,\d+)?/) != nil
                let punto = limpio.filter { $0 == "." }.count
                let normalizado: String
                if !limpio.contains(","), punto == 1, !esDeMiles {
                    normalizado = limpio
                } else {
                    normalizado = limpio.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                }
                if let valor = Decimal(string: normalizado, locale: Locale(identifier: "en_US_POSIX")) { resultado.append(valor) }
            }
            actual = ""
        }
        for caracter in texto {
            if caracter.isNumber || ((caracter == "." || caracter == ",") && !actual.isEmpty) {
                actual.append(caracter)
            } else {
                cerrar()
            }
        }
        cerrar()
        return resultado
    }

    public static func soloCifrasDe(_ hechos: [String], en texto: String) -> Bool {
        let permitidas = Set(hechos.flatMap(cifras(en:)))
        return cifras(en: texto).allSatisfy(permitidas.contains)
    }
}
