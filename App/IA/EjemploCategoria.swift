import EconoMyCore
import Foundation
import FoundationModels

/// Un comercio ya clasificado por el usuario, para enseñar al modelo cómo clasifica.
struct EjemploCategoria: Sendable {
    let comercio: String
    let categoria: String
}
