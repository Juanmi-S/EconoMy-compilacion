import EconoMyCore
import SwiftData
import SwiftUI

/// Un mensaje de la conversación con Emy.
struct MensajeEmy: Identifiable, Equatable {
    var id = UUID()
    let pregunta: String?
    let respuesta: RespuestaEmy?
}
