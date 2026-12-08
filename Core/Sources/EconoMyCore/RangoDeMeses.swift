import Foundation

/// Meses consecutivos, de `inicio` a `fin`, ambos incluidos. Un mes suelto es un rango de uno.
public struct RangoDeMeses: Hashable, Codable, Sendable {
    public let inicio: Mes
    public let fin: Mes

    public init(inicio: Mes, fin: Mes) {
        precondition(inicio <= fin, "El rango empieza después de terminar")
        self.inicio = inicio
        self.fin = fin
    }

    /// Un rango con el fin antes del inicio es un error de decodificación: sin esto, `meses`
    /// (`0..<numeroDeMeses`, con un número negativo) cerraba la app.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let inicio = try c.decode(Mes.self, forKey: .inicio)
        let fin = try c.decode(Mes.self, forKey: .fin)
        guard inicio <= fin else {
            throw DecodingError.dataCorruptedError(
                forKey: .fin, in: c, debugDescription: "El rango empieza (\(inicio)) después de terminar (\(fin))")
        }
        self.inicio = inicio
        self.fin = fin
    }

    public init(mes: Mes) {
        self.init(inicio: mes, fin: mes)
    }

    public var numeroDeMeses: Int {
        (fin.año - inicio.año) * 12 + fin.numero - inicio.numero + 1
    }

    public var meses: [Mes] {
        (0..<numeroDeMeses).map { inicio.desplazado($0) }
    }

    /// El rango de la misma duración que termina justo antes de este.
    public var anterior: RangoDeMeses {
        RangoDeMeses(inicio: inicio.desplazado(-numeroDeMeses), fin: inicio.desplazado(-1))
    }

    /// Primer instante del rango y primer instante después de él.
    public func limites(calendario: Calendar = .madrid) -> (desde: Date, hasta: Date) {
        (inicio.inicio(calendario: calendario), fin.siguiente.inicio(calendario: calendario))
    }
}
