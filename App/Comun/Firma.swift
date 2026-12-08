import Foundation

/// Huella de los datos de los que depende un cálculo: si la huella no cambia, el resultado
/// tampoco. Calcularla es mucho más barato que repetir el cálculo.
enum Firma {
    static func de(_ partes: any Hashable...) -> Int {
        var hasher = Hasher()
        for parte in partes {
            hasher.combine(AnyHashable(parte))
        }
        return hasher.finalize()
    }

    /// El día de hoy: los cálculos con «hoy» cambian al pasar la medianoche.
    static var hoy: Date { Calendar.madrid.startOfDay(for: .now) }
}
