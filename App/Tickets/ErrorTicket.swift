import EconoMyCore
import Foundation
import PDFKit
import UIKit
import Vision

enum ErrorTicket: LocalizedError {
    case sinTexto, sinTotal
    /// El archivo no se ha podido leer.
    case ilegible
    /// Topes de entrada: un archivo, un PDF o una tanda de fotos que no pueden ser un ticket.
    case demasiadoGrande, demasiadasPaginas, demasiadasImagenes

    var errorDescription: String? {
        switch self {
        case .sinTexto: "No se ha encontrado texto. Prueba con una foto más nítida y con buena luz."
        case .sinTotal: "No se ha encontrado el total del ticket."
        case .ilegible: "No se ha podido leer el archivo."
        case .demasiadoGrande: "El archivo es demasiado grande para ser un ticket."
        case .demasiadasPaginas: "El PDF tiene demasiadas páginas para ser un ticket."
        case .demasiadasImagenes: "Son demasiadas fotos para un solo ticket."
        }
    }
}
