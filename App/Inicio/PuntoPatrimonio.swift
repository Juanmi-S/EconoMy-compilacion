import Charts
import EconoMyCore
import SwiftData
import SwiftUI

struct PuntoPatrimonio: Identifiable {
    let fecha: Date
    let valor: Decimal
    var id: Date { fecha }
}
