import EconoMyCore
import Foundation
import FoundationModels

@Generable
struct ProductoGenerado {
    @Guide(description: "Nombre del producto tal como aparece en el ticket")
    var descripcion: String
    @Guide(description: "Importe de la línea, por ejemplo 2,45")
    var importe: String
}
