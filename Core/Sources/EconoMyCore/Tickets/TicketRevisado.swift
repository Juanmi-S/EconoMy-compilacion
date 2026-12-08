import Foundation

extension Ticket {
    /// El ticket con lo que el usuario ha corregido al revisarlo, antes de guardarlo. Los
    /// productos se quedan como se leyeron: si dejan de sumar el total, `cuadra` lo dice.
    ///
    /// Un comercio en blanco o un total que no sea mayor que cero no son correcciones: se
    /// queda lo que se leyó.
    public func corregido(comercio: String, fecha: Date?, total: Decimal) -> Ticket {
        var corregido = self
        let nombre = comercio.trimmingCharacters(in: .whitespacesAndNewlines)
        if !nombre.isEmpty { corregido.comercio = nombre }
        corregido.fecha = fecha
        let redondeado = Dinero.redondear(total)
        if redondeado > 0, redondeado <= Cotas.importeMaximo { corregido.total = redondeado }
        return corregido
    }

    /// `true` si es el mismo ticket que `otro`: mismo comercio (sin mirar mayúsculas ni
    /// tildes), mismo día y mismo total. Sirve para avisar antes de guardarlo dos veces.
    public func esElMismo(que otro: Ticket, calendario: Calendar = .madrid) -> Bool {
        guard total == otro.total, Texto.plegado(comercio) == Texto.plegado(otro.comercio) else { return false }
        switch (fecha, otro.fecha) {
        case (nil, nil): return true
        case let (mia?, suya?): return calendario.isDate(mia, inSameDayAs: suya)
        default: return false
        }
    }
}
