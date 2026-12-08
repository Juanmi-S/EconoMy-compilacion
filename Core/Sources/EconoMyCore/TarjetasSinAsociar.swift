import Foundation

/// Una tarjeta con la que se ha pagado con Apple Pay y que no es de ninguna cuenta: sus
/// pagos se han apuntado sin cuenta, y la app pide asociarla al abrirse (Flujo).
public struct TarjetaSinAsociar: Identifiable, Hashable, Sendable {
    /// El nombre tal como lo mandó Cartera en el pago más reciente.
    public let nombre: String
    /// Sus pagos sin cuenta, del más reciente al más antiguo.
    public let pagos: [UUID]
    public let ultimoPago: Date

    /// El nombre plegado: «VISA Oro» y «Visa oro» son la misma tarjeta.
    public var id: String { TarjetasSinAsociar.clave(nombre) }

    public init(nombre: String, pagos: [UUID], ultimoPago: Date) {
        self.nombre = nombre
        self.pagos = pagos
        self.ultimoPago = ultimoPago
    }
}

public enum TarjetasSinAsociar {
    /// Con lo que se compara el nombre de una tarjeta: sin mayúsculas, tildes ni espacios de más.
    public static func clave(_ nombre: String) -> String {
        Texto.plegado(nombre)
    }

    /// Los pagos con Apple Pay que siguen sin cuenta y traen el nombre de su tarjeta.
    private static func sinCuenta(_ movimientos: [Movimiento]) -> [(movimiento: Movimiento, clave: String)] {
        movimientos.compactMap { movimiento -> (movimiento: Movimiento, clave: String)? in
            guard movimiento.origen == .applePay, movimiento.cuentaID == nil, let tarjeta = movimiento.tarjeta else {
                return nil
            }
            let plegada = clave(tarjeta)
            return plegada.isEmpty ? nil : (movimiento, plegada)
        }
    }

    /// Las tarjetas por las que hay que preguntar: las de los pagos sin cuenta que no son de
    /// ninguna cuenta, de la del pago más reciente a la más antigua. Las `descartadas` (por
    /// su clave) son las que el usuario ha dicho que no se le pregunten.
    public static func pendientes(
        movimientos: [Movimiento], cuentas: [Cuenta], descartadas: Set<String> = []
    ) -> [TarjetaSinAsociar] {
        let porTarjeta = Dictionary(grouping: sinCuenta(movimientos)) { $0.clave }
        return porTarjeta.compactMap { clave, pagos -> TarjetaSinAsociar? in
            guard !descartadas.contains(clave) else { return nil }
            let ordenados = pagos.map { $0.movimiento }.sorted { ($0.fecha, $0.id.uuidString) > ($1.fecha, $1.id.uuidString) }
            guard let ultimo = ordenados.first, let nombre = ultimo.tarjeta,
                  AsignadorDeCuenta.cuenta(paraTarjeta: nombre, en: cuentas) == nil
            else { return nil }
            return TarjetaSinAsociar(
                nombre: nombre.trimmingCharacters(in: .whitespacesAndNewlines),
                pagos: ordenados.map(\.id), ultimoPago: ultimo.fecha)
        }
        .sorted { ($0.ultimoPago, $0.id) > ($1.ultimoPago, $1.id) }
    }

    /// Pagos que se quedaron sin cuenta y cuya tarjeta ya es de una (se asoció después, en
    /// Ajustes): a qué cuenta va cada uno.
    public static func porAsignar(movimientos: [Movimiento], cuentas: [Cuenta]) -> [UUID: UUID] {
        var destino: [UUID: UUID] = [:]
        for (movimiento, _) in sinCuenta(movimientos) {
            if let cuenta = AsignadorDeCuenta.cuenta(paraTarjeta: movimiento.tarjeta, en: cuentas) {
                destino[movimiento.id] = cuenta.id
            }
        }
        return destino
    }

    /// La cuenta con la tarjeta añadida. Si ya tenía una con ese nombre, no se repite.
    public static func asociar(_ tarjeta: String, a cuenta: Cuenta) -> Cuenta {
        let nombre = tarjeta.trimmingCharacters(in: .whitespacesAndNewlines)
        let plegada = clave(nombre)
        guard !plegada.isEmpty, !cuenta.tarjetas.contains(where: { clave($0.nombre) == plegada }) else { return cuenta }
        var cuenta = cuenta
        cuenta.tarjetas.append(Tarjeta(nombre: nombre))
        return cuenta
    }
}
