import EconoMyCore
import Foundation
import SwiftData

@Model
final class PrecioGuardado {
    // El valor de un activo es su último precio.
    #Index<PrecioGuardado>([\.activoID], [\.fecha])

    var activoID: UUID = UUID()
    var fecha: Date = Date()
    var valor: Decimal = 0

    init(_ precio: PrecioActivo) {
        activoID = precio.activoID
        fecha = precio.fecha
        valor = precio.valor
    }

    var nucleo: PrecioActivo {
        PrecioActivo(activoID: activoID, fecha: fecha, valor: valor)
    }
}
