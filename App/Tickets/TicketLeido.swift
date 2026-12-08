import EconoMyCore
import Foundation
import PDFKit
import UIKit
import Vision

/// Un ticket ya leído, listo para revisar y guardar.
struct TicketLeido: Sendable {
    enum Metodo: Sendable {
        /// Lector exacto de Mercadona o Carrefour.
        case lectorPropio
        /// Apple Intelligence (otros comercios).
        case inteligencia
        /// Solo total, fecha y tarjeta.
        case basico
    }

    var ticket: Ticket
    var texto: String
    var archivo: Data
    var tipoArchivo: String
    var metodo: Metodo
}
