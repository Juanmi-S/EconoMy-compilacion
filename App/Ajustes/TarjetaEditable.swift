import EconoMyCore
import SwiftData
import SwiftUI

struct TarjetaEditable: Identifiable {
    let id = UUID()
    var nombre: String
    var ultimos4: String = ""

    var tarjeta: Tarjeta {
        Tarjeta(nombre: nombre.limpio, ultimos4: String(ultimos4.filter(\.isNumber).prefix(4)))
    }
}
