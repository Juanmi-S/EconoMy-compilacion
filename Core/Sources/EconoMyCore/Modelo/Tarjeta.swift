import Foundation

/// Una tarjeta asociada a una cuenta. El nombre sirve para los pagos con Apple Pay
/// (es el que aparece en Cartera) y los 4 últimos dígitos para los tickets.
public struct Tarjeta: Hashable, Codable, Sendable {
    public var nombre: String
    public var ultimos4: String

    public init(nombre: String = "", ultimos4: String = "") {
        self.nombre = nombre
        self.ultimos4 = ultimos4
    }

    /// "Visa ··1234"
    public var descripcion: String {
        switch (nombre.isEmpty, ultimos4.isEmpty) {
        case (false, false): "\(nombre) ··\(ultimos4)"
        case (false, true): nombre
        case (true, false): "Tarjeta ··\(ultimos4)"
        case (true, true): "Tarjeta"
        }
    }
}
