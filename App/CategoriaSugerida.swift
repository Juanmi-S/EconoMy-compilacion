import EconoMyCore
import FoundationModels
import SwiftUI

/// Salida estructurada que pedimos al modelo: solo puede elegir una de estas categorías.
@Generable
struct CategoriaSugerida {
    @Guide(
        description: "La categoría de gasto que mejor encaja con el comercio",
        .anyOf([
            "Supermercado", "Restaurantes", "Transporte", "Ocio", "Compras",
            "Suscripciones", "Salud", "Viajes", "Suministros", "Otros",
        ])
    )
    var categoria: String
}
