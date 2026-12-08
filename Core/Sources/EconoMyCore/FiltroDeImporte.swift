import Foundation

/// Un tramo de importes para filtrar transacciones: «entre 10 y 50 €», «desde 100 €»,
/// «hasta 20 €». Cuenta el importe sin signo: un gasto de 23,40 € y un ingreso de 23,40 €
/// están los dos entre 10 y 50.
public struct FiltroDeImporte: Hashable, Sendable {
    public let minimo: Decimal?
    public let maximo: Decimal?

    /// `nil` si no pone ningún límite. Los límites valen sin signo y, si vienen al revés
    /// (de 50 a 10), se ordenan.
    public init?(minimo: Decimal?, maximo: Decimal?) {
        let desde = minimo.map { abs($0) }
        let hasta = maximo.map { abs($0) }
        guard desde != nil || hasta != nil else { return nil }
        if let desde, let hasta, desde > hasta {
            self.minimo = hasta
            self.maximo = desde
        } else {
            self.minimo = desde
            self.maximo = hasta
        }
    }

    /// Si el importe (con el signo que traiga) cae en el tramo, con los dos extremos dentro.
    public func admite(_ importe: Decimal) -> Bool {
        let valor = abs(importe)
        if let minimo, valor < minimo { return false }
        if let maximo, valor > maximo { return false }
        return true
    }
}
