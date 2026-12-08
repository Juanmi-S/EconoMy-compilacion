import EconoMyCore
import Foundation
import FoundationModels
import SwiftData

/// Lo que Emy necesita de la base de datos y de Apple Intelligence.
@MainActor
enum ServicioEmy {
    /// La voz elegida en Ajustes → Emy → «Cómo te responde».
    nonisolated static let claveVoz = "vozEmy"

    static var vozGuardada: VozEmy {
        UserDefaults.standard.string(forKey: claveVoz).flatMap(VozEmy.init(rawValue:)) ?? .cercana
    }

    /// Los datos personales (sin cuentas compartidas) en los tipos del núcleo.
    static func datos(contexto: ModelContext) -> DatosEmy {
        let cuentas = contexto.leer(FetchDescriptor<CuentaGuardada>()).map(\.nucleo)
        let movimientos = contexto.leer(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
        let personales = CuentasCompartidas.personales(cuentas: cuentas, movimientos: movimientos)
        return DatosEmy(
            cuentas: personales.cuentas.filter { !$0.archivada },
            movimientos: personales.movimientos,
            categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()).map(\.nucleo),
            presupuestos: contexto.leer(FetchDescriptor<PresupuestoGuardado>()).map(\.nucleo),
            cartera: ServicioInversiones.datos(contexto: contexto),
            metas: contexto.leer(FetchDescriptor<MetaGuardada>()).map(\.nucleo),
            ajustesRecurrentes: contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>()).map(\.nucleo))
    }

    /// Los comercios del usuario, de más a menos usados.
    static func comercios(en datos: DatosEmy, limite: Int = 200) -> [String] {
        let veces = Dictionary(
            datos.movimientos.filter { !$0.comercio.isEmpty }.map { ($0.comercio, 1) }, uniquingKeysWith: +)
        return veces.sorted { $0.value > $1.value }.prefix(limite).map(\.key)
    }

    /// Las reglas entienden las preguntas habituales (y las sugerencias) siempre igual; Apple
    /// Intelligence solo entra cuando las reglas no saben qué se pregunta.
    static func interpretar(
        _ pregunta: String, datos: DatosEmy, anterior: Consulta?, alias: [String: String] = [:], ia: any ServicioIA,
        limite: Double = 6, registro: Diagnostico = .compartido
    ) async -> Consulta {
        let categorias = datos.categorias.filter { !$0.oculta }.map(\.nombre)
        let comercios = comercios(en: datos)
        let reglas = InterpreteDeReglas.interpretar(
            pregunta, categorias: categorias, comercios: comercios, anterior: anterior, alias: alias)
        guard reglas.tipo == .desconocida, ia.disponible else { return reglas }
        // Si vence el límite, `conLimite` lo deja en Diagnóstico: Emy solo dice que no ha entendido.
        let modelo = await conLimite(segundos: limite, operacion: .interpretarConsulta, registro: registro) {
            await ia.interpretarConsulta(
                pregunta, categorias: categorias, comercios: Array(comercios.prefix(40)), anterior: anterior)
        }
        return modelo ?? reglas
    }

    // MARK: Validar lo que devuelve el modelo

    /// El tipo de consulta que ha dicho el modelo. Si no es uno de los que la app conoce, queda
    /// en Diagnóstico «respuesta no válida» con el nombre del campo («tipo»), nunca con su valor.
    nonisolated static func tipoValido(_ texto: String, registro: Diagnostico = .compartido) -> TipoConsulta? {
        let tipo = TipoConsulta(rawValue: texto)
        if tipo == nil { registro.respuestaNoValida(.interpretarConsulta, campo: "tipo") }
        return tipo
    }

    /// El valor de un campo del modelo si es uno de los que se le dieron (`lista`). «Ninguna» o
    /// «ninguno» es una respuesta normal; cualquier otra cosa que no esté en la lista se descarta
    /// y se anota el nombre del campo, no lo que dijo.
    nonisolated static func valorElegido(
        _ valor: String?, de lista: [String], campo: String, registro: Diagnostico = .compartido
    ) -> String? {
        guard let valor else { return nil }
        if lista.contains(valor) { return valor }
        if valor != "ninguna", valor != "ninguno" { registro.respuestaNoValida(.interpretarConsulta, campo: campo) }
        return nil
    }

    /// La respuesta de Emy. Si no ha entendido la pregunta y no hay Apple Intelligence, lo dice:
    /// sin el modelo solo entiende las preguntas que conocen las reglas.
    static func responder(
        _ consulta: Consulta, datos: DatosEmy, hoy: Date = .now, voz: VozEmy? = nil, ia: any ServicioIA
    ) -> RespuestaEmy {
        var respuesta = Emy.responder(consulta, datos: datos, hoy: hoy, voz: voz ?? vozGuardada)
        if respuesta.consulta.tipo == .desconocida, !ia.disponible {
            respuesta.texto += " " + TextosDeIA.emySinModelo
        }
        return respuesta
    }

    // MARK: Memoria (solo en el iPhone)

    /// Lo que el usuario le ha enseñado: alias → categoría o comercio.
    static func alias(contexto: ModelContext) -> [String: String] {
        let guardados = contexto.leer(FetchDescriptor<AliasEmyGuardado>())
        return Dictionary(guardados.map { ($0.alias, $0.destino) }, uniquingKeysWith: { _, nuevo in nuevo })
    }

    static func aprender(_ consulta: Consulta, contexto: ModelContext) {
        guard let alias = consulta.alias, let destino = consulta.categoria ?? consulta.comercio else { return }
        let existentes = contexto.leer(FetchDescriptor<AliasEmyGuardado>())
        for anterior in existentes where anterior.alias.localizedCaseInsensitiveCompare(alias) == .orderedSame {
            contexto.delete(anterior)
        }
        contexto.insert(AliasEmyGuardado(alias: alias, destino: destino))
        contexto.guardar()
    }

    /// La conversación guardada, de la más antigua a la más reciente (las últimas 100).
    static func conversacion(contexto: ModelContext) -> [MensajeEmy] {
        var descriptor = FetchDescriptor<MensajeEmyGuardado>(sortBy: [SortDescriptor(\.fecha, order: .reverse)])
        descriptor.fetchLimit = 100
        let guardados = contexto.leer(descriptor)
        return guardados.reversed().compactMap { guardado in
            if let pregunta = guardado.pregunta {
                return MensajeEmy(id: guardado.id, pregunta: pregunta, respuesta: nil)
            }
            guard let datos = guardado.respuesta,
                  let respuesta = try? JSONDecoder().decode(RespuestaEmy.self, from: datos) else { return nil }
            return MensajeEmy(id: guardado.id, pregunta: nil, respuesta: respuesta)
        }
    }

    static func guardar(_ mensaje: MensajeEmy, contexto: ModelContext) {
        contexto.insert(MensajeEmyGuardado(
            id: mensaje.id, pregunta: mensaje.pregunta,
            respuesta: mensaje.respuesta.flatMap { try? JSONEncoder().encode($0) }))
        contexto.guardar()
    }

    static func borrarConversacion(contexto: ModelContext) {
        for mensaje in contexto.leer(FetchDescriptor<MensajeEmyGuardado>()) { contexto.delete(mensaje) }
        contexto.guardar()
    }

    /// «Olvidar lo que recuerda Emy»: la conversación y todo lo que ha aprendido.
    static func olvidarTodo(contexto: ModelContext) {
        borrarConversacion(contexto: contexto)
        for alias in contexto.leer(FetchDescriptor<AliasEmyGuardado>()) { contexto.delete(alias) }
        contexto.guardar()
    }

    // MARK: Resumen del mes (PRD, ASI-2)

    nonisolated static let claveResumen = "ultimoResumenEnviado"
    /// `true` mientras se prepara un resumen: la app llama dos veces seguidas al arrancar.
    private static var resumenEnMarcha = false

    /// El cuerpo del aviso del resumen cuando el bloqueo está activado: sin cifras, y diciendo
    /// dónde verlo (el chat de Emy responde a «resumen de noviembre»).
    static func textoSinCifras(de mes: Mes) -> String {
        "Ya tienes el resumen de \(Formato.nombreMes(mes)). Pregúntaselo a Emy."
    }

    /// Al abrir la app a partir del día 1: el resumen del mes que acaba de cerrar, una sola vez.
    /// Apple Intelligence lo redacta si puede; si su texto cambia alguna cifra, se usan las líneas
    /// de la plantilla.
    ///
    /// Solo se da por enviado cuando iOS ha aceptado el aviso: antes se apuntaba como enviado
    /// nada más empezar y, si después fallaba o no había permiso, el resumen se perdía.
    static func enviarResumenSiToca(
        contexto: ModelContext, ia: any ServicioIA, hoy: Date = .now,
        centro: any CentroDeAvisos = Avisos.centro, ajustes: UserDefaults = .standard
    ) async {
        let mes = Mes(contiene: hoy).anterior
        guard !resumenEnMarcha, ajustes.string(forKey: claveResumen) != mes.description else { return }
        let datos = datos(contexto: contexto)
        guard datos.movimientos.contains(where: { mes.contiene($0.fecha) }) else { return }
        resumenEnMarcha = true
        defer { resumenEnMarcha = false }
        // Sin permiso no se redacta nada: si el usuario lo concede después, el resumen llega.
        guard await centro.puedeAvisar() else { return }

        let cuerpo: String
        if Avisos.conImportes(ajustes) {
            let resumen = Emy.resumenDelMes(mes, datos: datos, hoy: hoy)
            let hechos = resumen.lineas.map { $0.replacingOccurrences(of: "**", with: "") }
            var texto = hechos.joined(separator: " ")
            if ia.disponible,
               let redactado = await conLimite(
                   segundos: 10, operacion: .redactarResumen,
                   { await ia.redactarResumen(hechos, mes: Formato.nombreMes(mes)) }),
               ValidadorDeCifras.soloCifrasDe(hechos, en: redactado) {
                texto = redactado
            }
            cuerpo = texto
        } else {
            // Con el bloqueo activado el aviso no lleva cifras: el resumen se lee en la app,
            // preguntándoselo a Emy, y no hace falta llamar al modelo.
            cuerpo = textoSinCifras(de: mes)
        }

        do {
            try await centro.programar(Aviso(
                id: "resumen-\(mes)", titulo: "\(Formato.nombreMes(mes).conMayuscula), en pocas líneas", cuerpo: cuerpo))
            ajustes.set(mes.description, forKey: claveResumen)
        } catch {
            Diagnostico.compartido.error(.avisos, error)
        }
    }
}

// MARK: - Apple Intelligence

extension ServicioIAFoundation {

    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? {
        guard disponible, !pregunta.limpio.isEmpty else { return nil }
        let instrucciones = """
            Entiendes preguntas sobre las finanzas personales de una persona en España y las conviertes \
            en una consulta. No respondes ni calculas nada: solo clasificas la pregunta. \
            Tipos: gasto (cuánto gastó en una categoría o comercio), principales (en qué gasta más), \
            ingresos, ahorro, presupuesto, recurrentes (recibos y suscripciones próximos), patrimonio \
            (cuánto tiene), resumen (un mes en pocas líneas), comparar (dos periodos, dos comercios o dos \
            categorías: «¿gasté más en octubre que en marzo?», «¿gasto más en Mercadona o en Carrefour?»), \
            consejos (en qué puede ahorrar o cómo van sus gastos), devoluciones (lo que le han devuelto o \
            reembolsado), fueraDeAlcance (consejos de inversión u otros temas), desconocida. \
            Al comparar, «medida» dice si compara gasto, ingresos o ahorro.
            """
        var prompt = "Pregunta: \(pregunta)"
        if let anterior {
            prompt += "\nPregunta anterior: tipo \(anterior.tipo.rawValue)"
                + (anterior.categoria.map { ", categoría \($0)" } ?? "")
                + (anterior.comercio.map { ", comercio \($0)" } ?? "")
        }
        let periodos = ["sin indicar", "este mes", "mes pasado", "este año"] + Formato.nombresDeMeses
        do {
            // Esquema dinámico: las categorías y los comercios son los del usuario.
            let esquema = try GenerationSchema(
                root: DynamicGenerationSchema(
                    name: "Consulta",
                    properties: [
                        DynamicGenerationSchema.Property(
                            name: "tipo", description: "Qué quiere saber",
                            schema: DynamicGenerationSchema(name: "Tipo", anyOf: TipoConsulta.allCases.map(\.rawValue))),
                        DynamicGenerationSchema.Property(
                            name: "periodo", description: "De qué periodo habla",
                            schema: DynamicGenerationSchema(name: "Periodo", anyOf: periodos)),
                        DynamicGenerationSchema.Property(
                            name: "categoria", description: "La categoría que nombra, o ninguna",
                            schema: DynamicGenerationSchema(name: "Categoria", anyOf: ["ninguna"] + categorias)),
                        DynamicGenerationSchema.Property(
                            name: "comercio", description: "El comercio que nombra, o ninguno",
                            schema: DynamicGenerationSchema(name: "Comercio", anyOf: ["ninguno"] + comercios)),
                        DynamicGenerationSchema.Property(
                            name: "otraCategoria", description: "Al comparar dos categorías, la segunda; si no, ninguna",
                            schema: DynamicGenerationSchema(name: "OtraCategoria", anyOf: ["ninguna"] + categorias)),
                        DynamicGenerationSchema.Property(
                            name: "otroComercio", description: "Al comparar dos comercios, el segundo; si no, ninguno",
                            schema: DynamicGenerationSchema(name: "OtroComercio", anyOf: ["ninguno"] + comercios)),
                        DynamicGenerationSchema.Property(
                            name: "medida", description: "Al comparar, qué compara",
                            schema: DynamicGenerationSchema(name: "Medida", anyOf: MedidaComparacion.allCases.map(\.rawValue))),
                    ]),
                dependencies: [])
            let sesion = LanguageModelSession(instructions: instrucciones)
            let contenido = try await sesion.respond(to: prompt, schema: esquema).content
            guard let tipo = ServicioEmy.tipoValido(try contenido.value(String.self, forProperty: "tipo")) else { return nil }
            let elegida = { (propiedad: String, lista: [String]) -> String? in
                let valor = try? contenido.value(String.self, forProperty: propiedad)
                return ServicioEmy.valorElegido(valor, de: lista, campo: propiedad)
            }
            let categoria = elegida("categoria", categorias)
            let comercio = elegida("comercio", comercios)
            if tipo == .comparar {
                let medida = (try? contenido.value(String.self, forProperty: "medida"))
                    .flatMap { MedidaComparacion(rawValue: $0) } ?? .gasto
                return InterpreteDeReglas.comparacion(
                    pregunta: pregunta, primera: (categoria, comercio),
                    segunda: (elegida("otraCategoria", categorias), elegida("otroComercio", comercios)), medida: medida)
            }
            // Las fechas las lee el código; el modelo solo cuando el código no encuentra ninguna.
            let textoPeriodo = try contenido.value(String.self, forProperty: "periodo")
            let periodo: PeriodoConsulta = InterpreteDeReglas.periodos(en: pregunta, hoy: .now).first ?? {
                switch textoPeriodo {
                case "este mes": return .mesActual
                case "mes pasado": return .mesPasado
                case "este año": return .año
                default: return Formato.nombresDeMeses.firstIndex(of: textoPeriodo).map { PeriodoConsulta.mes($0 + 1) } ?? .sinIndicar
                }
            }()
            return Consulta(tipo: tipo, periodo: periodo, categoria: categoria, comercio: comercio)
        } catch {
            Diagnostico.compartido.error(.interpretarConsulta, error)
            return nil
        }
    }

    func redactarResumen(_ hechos: [String], mes: String) async -> String? {
        guard disponible, !hechos.isEmpty else { return nil }
        let instrucciones = """
            Escribes el resumen mensual de una app de finanzas personales en España, de tú, con un tono \
            amable, claro y motivador. Usa solo los datos que se te dan: no añadas ni cambies ninguna cifra \
            y escríbelas igual que aparecen. Como mucho tres frases, sin emojis ni signos de exclamación.
            """
        do {
            let sesion = LanguageModelSession(instructions: instrucciones)
            let respuesta = try await sesion.respond(to: "Datos de \(mes):\n" + hechos.map { "- \($0)" }.joined(separator: "\n"))
            return respuesta.content.limpio
        } catch {
            Diagnostico.compartido.error(.redactarResumen, error)
            return nil
        }
    }
}

extension ServicioIASimulado {
    /// En las capturas, Emy usa solo las reglas.
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? { nil }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}
