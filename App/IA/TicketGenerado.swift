import EconoMyCore
import Foundation
import FoundationModels

@Generable
struct TicketGenerado {
    @Guide(description: "Nombre comercial de la tienda, por ejemplo Lidl o Farmacia López")
    var comercio: String
    @Guide(description: "Fecha de la compra en formato AAAA-MM-DD")
    var fecha: String
    @Guide(description: "Hora de la compra en formato HH:MM, o vacío si no aparece")
    var hora: String
    @Guide(description: "Total pagado tal como aparece en el ticket, por ejemplo 23,45")
    var total: String
    @Guide(description: "Los 4 últimos dígitos de la tarjeta si aparecen; si no, vacío")
    var tarjeta: String
    @Guide(description: "Cada producto comprado con su importe final", .maximumCount(40))
    var productos: [ProductoGenerado]
}
