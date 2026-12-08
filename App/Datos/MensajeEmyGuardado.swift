import EconoMyCore
import Foundation
import SwiftData

/// Un mensaje de la conversación con Emy: la pregunta o la respuesta en JSON.
@Model
final class MensajeEmyGuardado {
    var id: UUID = UUID()
    var fecha: Date = Date()
    var pregunta: String? = nil
    var respuesta: Data? = nil

    init(id: UUID, fecha: Date = .now, pregunta: String?, respuesta: Data?) {
        self.id = id
        self.fecha = fecha
        self.pregunta = pregunta
        self.respuesta = respuesta
    }
}
