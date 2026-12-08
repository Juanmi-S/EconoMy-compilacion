import EconoMyCore
import Foundation
import FoundationModels

struct ServicioIAFoundation: ServicioIA {

    var disponible: Bool { SystemLanguageModel.default.isAvailable }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? {
        guard disponible, !categorias.isEmpty, !comercio.isEmpty else { return nil }

        let instrucciones = """
            Eres el clasificador de gastos de una app de finanzas personales en España. \
            Recibes el nombre de un comercio y el importe de un pago con tarjeta, y eliges la categoría \
            que mejor encaja de una lista cerrada. Si dudas, elige la más probable para un comercio español con ese nombre.
            """
        var prompt = "Comercio: \(comercio)\nImporte: \(Formato.dinero(importe))"
        if !ejemplos.isEmpty {
            prompt += "\n\nAsí clasifica este usuario otros comercios:\n"
                + ejemplos.prefix(10).map { "- \($0.comercio): \($0.categoria)" }.joined(separator: "\n")
        }

        do {
            // Esquema dinámico: la lista de categorías es la del usuario, no una fija en el código.
            let esquema = try GenerationSchema(
                root: DynamicGenerationSchema(
                    name: "Clasificacion",
                    properties: [
                        DynamicGenerationSchema.Property(
                            name: "categoria",
                            description: "La categoría de gasto que mejor encaja",
                            schema: DynamicGenerationSchema(name: "Categoria", anyOf: categorias)),
                    ]),
                dependencies: [])
            let sesion = LanguageModelSession(instructions: instrucciones)
            let respuesta = try await sesion.respond(to: prompt, schema: esquema)
            let elegida = try respuesta.content.value(String.self, forProperty: "categoria")
            return categorias.first { $0 == elegida }
        } catch {
            Diagnostico.compartido.error(.sugerirCategoria, error)
            return nil
        }
    }

    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? {
        guard disponible, !texto.limpio.isEmpty else { return nil }

        let instrucciones = """
            Conviertes frases sobre gastos e ingresos en datos para una app de finanzas personales en España. \
            No inventes importes: si la frase no dice cuánto, deja el importe vacío.
            """
        let prompt = """
            Hoy es \(Formato.diaCompleto(hoy)) (\(Formato.iso(hoy))).
            Categorías posibles: \(categorias.joined(separator: ", ")).
            Cuentas posibles: \(cuentas.joined(separator: ", ")).
            Frase: \(texto)
            """
        do {
            let sesion = LanguageModelSession(instructions: instrucciones)
            let respuesta = try await sesion.respond(to: prompt, generating: ApunteGenerado.self)
            return Validador.borrador(respuesta.content, hoy: hoy, categorias: categorias, cuentas: cuentas)
        } catch {
            Diagnostico.compartido.error(.interpretarApunte, error)
            return nil
        }
    }
}

/// La sesión que se precalienta al abrir Emy. Se guarda para que el sistema mantenga el modelo
/// cargado mientras se escribe la pregunta; cada pregunta usa después su propia sesión.
@MainActor
private enum SesionCaliente {
    static var sesion: LanguageModelSession?
}

extension ServicioIAFoundation {

    func precalentar() async {
        guard disponible else { return }
        await MainActor.run {
            let sesion = LanguageModelSession(instructions: "Entiendes preguntas sobre las finanzas personales de una persona en España.")
            sesion.prewarm()
            SesionCaliente.sesion = sesion
        }
    }

    func leerTicket(_ texto: String) async -> Ticket? {
        guard disponible else { return nil }
        let instrucciones = """
            Lees tickets de compra españoles y extraes sus datos. Copia los importes tal como aparecen. \
            No inventes productos ni importes que no estén en el ticket.
            """
        do {
            let sesion = LanguageModelSession(instructions: instrucciones)
            // El modelo tiene poco contexto: los tickets largos se recortan.
            let respuesta = try await sesion.respond(
                to: "Ticket:\n\(String(texto.prefix(3500)))", generating: TicketGenerado.self)
            return Validador.ticket(respuesta.content)
        } catch {
            Diagnostico.compartido.error(.leerTicketConIA, error)
            return nil
        }
    }
}
