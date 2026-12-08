import Foundation

/// Las transacciones de un día, para las listas agrupadas por fecha.
struct GrupoDia: Identifiable {
    let dia: Date
    let movimientos: [MovimientoGuardado]
    var id: Date { dia }
}
