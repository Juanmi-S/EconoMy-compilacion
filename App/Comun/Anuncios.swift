import Accessibility
import SwiftUI

/// Lo que VoiceOver dice sin que el usuario vaya a buscarlo: algo que ha aparecido en otra
/// parte de la pantalla, lejos de donde tiene puesto el foco (la respuesta de Emy mientras
/// sigue en el campo de texto, la barra de «Deshacer» al borrar una transacción).
@MainActor
enum Anuncios {
    /// El último anuncio, para las pruebas.
    private(set) static var ultimo: String?

    /// `true` si llegar hasta un botón lleva su tiempo: con VoiceOver, con Control por botón
    /// o en una prueba de interfaz. Lo que se va solo de la pantalla espera más.
    static var conAyuda: Bool {
        UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
            || ModoArranque.actual == .pruebas
    }

    static func decir(_ texto: String) {
        ultimo = texto
        AccessibilityNotification.Announcement(texto).post()
    }
}
