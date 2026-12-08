import EconoMyCore
import Foundation
import SwiftData

@Model
final class OperacionGuardada {
    var id: UUID = UUID()
    var activoID: UUID = UUID()
    var fecha: Date = Date()
    var tipoRaw: String = TipoOperacion.compra.rawValue
    var cantidad: Decimal = 0
    var precio: Decimal = 0
    var gastos: Decimal = 0
    var estadoRaw: String = EstadoOperacion.confirmada.rawValue
    var planID: UUID? = nil

    init(_ operacion: Operacion) {
        id = operacion.id
        activoID = operacion.activoID
        fecha = operacion.fecha
        tipoRaw = operacion.tipo.rawValue
        cantidad = operacion.cantidad
        precio = operacion.precio
        gastos = operacion.gastos
        estadoRaw = operacion.estado.rawValue
        planID = operacion.planID
    }

    var tipo: TipoOperacion {
        get { TipoOperacion(rawValue: tipoRaw) ?? .compra }
        set { tipoRaw = newValue.rawValue }
    }

    var estado: EstadoOperacion {
        get { EstadoOperacion(rawValue: estadoRaw) ?? .confirmada }
        set { estadoRaw = newValue.rawValue }
    }

    var nucleo: Operacion {
        Operacion(
            id: id, activoID: activoID, fecha: fecha, tipo: tipo, cantidad: cantidad, precio: precio,
            gastos: gastos, estado: estado, planID: planID)
    }
}
