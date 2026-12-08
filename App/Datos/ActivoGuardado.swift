import EconoMyCore
import Foundation
import SwiftData

@Model
final class ActivoGuardado {
    var id: UUID = UUID()
    var isin: String = ""
    var ticker: String = ""
    var nombre: String = ""
    var tipoRaw: String = TipoActivo.etf.rawValue
    var cuentaID: UUID? = nil

    init(_ activo: Activo) {
        id = activo.id
        isin = activo.isin
        ticker = activo.ticker
        nombre = activo.nombre
        tipoRaw = activo.tipo.rawValue
        cuentaID = activo.cuentaID
    }

    var tipo: TipoActivo {
        get { TipoActivo(rawValue: tipoRaw) ?? .etf }
        set { tipoRaw = newValue.rawValue }
    }

    var nucleo: Activo {
        Activo(id: id, isin: isin, ticker: ticker, nombre: nombre, tipo: tipo, cuentaID: cuentaID)
    }
}
