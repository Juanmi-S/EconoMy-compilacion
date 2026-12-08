import AppIntents
import EconoMyCore
import Foundation
import SwiftData

/// Frases de Siri y acciones que aparecen en Atajos sin configurar nada.
struct AtajosEconoMy: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ApuntarIntent(),
            phrases: [
                "Apuntar en \(.applicationName)",
                "Apuntar un gasto en \(.applicationName)",
            ],
            shortTitle: "Apuntar",
            systemImageName: "square.and.pencil")
        AppShortcut(
            intent: PreguntarAEmyIntent(),
            phrases: [
                "Pregúntale a Emy en \(.applicationName)",
                "Preguntar a \(.applicationName)",
            ],
            shortTitle: "Preguntar a Emy",
            systemImageName: "sparkles")
    }
}
