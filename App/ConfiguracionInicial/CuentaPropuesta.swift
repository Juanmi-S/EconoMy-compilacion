import EconoMyCore
import SwiftData
import SwiftUI

struct CuentaPropuesta: Identifiable {
    let id = UUID()
    var incluir = true
    var nombre: String
    var entidad: String
    var tipo: TipoCuenta
    var saldo = ""
    /// El día al que se refiere el saldo. De serie, hoy: el que se ve ahora en el banco.
    var fechaSaldo = Date.now
    var tarjeta = ""
    var ultimos4 = ""

    static var iniciales: [CuentaPropuesta] {
        [
            CuentaPropuesta(nombre: "Cuenta corriente", entidad: "", tipo: .corriente),
            CuentaPropuesta(nombre: "Cuenta de ahorro", entidad: "", tipo: .remunerada),
        ]
    }
}
