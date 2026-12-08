import UIKit

/// La vibración breve con la que el iPhone confirma que algo se ha guardado (DESIGN.md). Se
/// pide a mano y no con `sensoryFeedback`, porque la pantalla que guarda se cierra en el mismo
/// momento y ya no está para darla.
@MainActor
enum Hapticos {
    /// Algo se ha guardado o confirmado.
    static func hecho() {
        // En las pruebas y al fotografiar pantallas no hay nadie que la note.
        guard !ModoArranque.actual.enMemoria else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
