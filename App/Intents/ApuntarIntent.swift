import AppIntents
import EconoMyCore
import Foundation
import SwiftData

/// "Oye Siri, apuntar en EconoMy" o la acción de Atajos con una frase (PRD, CAP-2).
struct ApuntarIntent: AppIntent {
    static let title: LocalizedStringResource = "Apuntar en EconoMy"
    static let description = IntentDescription(
        "Apunta un gasto o un ingreso escrito con tus palabras, por ejemplo «45 € cena con amigos ayer».")
    /// Con el iPhone bloqueado pide Face ID: nadie apunta nada en tu nombre.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Texto", requestValueDialog: "¿Qué quieres apuntar?")
    var texto: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard !Almacen.falloAlAbrir else {
            return .result(dialog: "No he podido abrir tus datos. Abre EconoMy para revisarlo.")
        }
        // Sin Apple Intelligence (o si no responde a tiempo) la frase la leen las reglas.
        let ia = IA.actual
        let contexto = Almacen.compartido.mainContext
        let resultado = await ApuntePorFrase.apuntar(texto, ia: ia, en: contexto)
        if case .apuntado = resultado {
            await AvisosDeControl.avisarDePresupuestos(contexto: contexto, preguntar: false)
        }
        let dicho = ApuntePorFrase.dialogo(resultado, hayModelo: ia.disponible)
        return .result(dialog: "\(dicho)")
    }
}
