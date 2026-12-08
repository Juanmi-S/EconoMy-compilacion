import AppIntents
import EconoMyCore
import Foundation
import SwiftData

/// «Oye Siri, pregúntale a Emy en EconoMy» (PRD, ASI-3): responde en voz alta con la cifra
/// que calcula la app, sin abrirla.
struct PreguntarAEmyIntent: AppIntent {
    static let title: LocalizedStringResource = "Preguntar a Emy"
    static let description = IntentDescription(
        "Pregunta por tus gastos, presupuestos, pagos recurrentes o ahorro. Emy responde con las cifras de EconoMy.")
    /// Con el iPhone bloqueado pide Face ID: Emy no dice tus cifras a quien lo tenga en la mano.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Pregunta", requestValueDialog: "¿Qué quieres saber?")
    var pregunta: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard !Almacen.falloAlAbrir else {
            return .result(dialog: "No he podido abrir tus datos. Abre EconoMy para revisarlo.")
        }
        let contexto = Almacen.compartido.mainContext
        let datos = ServicioEmy.datos(contexto: contexto)
        let consulta = await ServicioEmy.interpretar(
            pregunta, datos: datos, anterior: nil, alias: ServicioEmy.alias(contexto: contexto), ia: IA.actual)
        let respuesta = Emy.responder(consulta, datos: datos, hoy: .now, voz: ServicioEmy.vozGuardada)
        if respuesta.consulta.tipo == .aprender { ServicioEmy.aprender(respuesta.consulta, contexto: contexto) }
        return .result(dialog: "\(respuesta.textoHablado)")
    }
}
