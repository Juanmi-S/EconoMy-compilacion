import Foundation

/// Un gasto que espera a que Apple Intelligence le sugiera categoría.
public struct PendienteDeCategoria: Equatable, Sendable {
    public let id: UUID
    public let comercio: String
    /// En positivo.
    public let importe: Decimal

    public init(id: UUID, comercio: String, importe: Decimal) {
        self.id = id
        self.comercio = comercio
        self.importe = importe
    }
}

/// Los pendientes de un mismo comercio: se pregunta una vez y la respuesta vale para todos.
public struct GrupoPorCategorizar: Equatable, Sendable {
    /// El comercio sin mayúsculas ni tildes: lo que distingue un grupo de otro.
    public let clave: String
    /// El comercio tal como está escrito en el primero que llegó.
    public let comercio: String
    /// El importe del medio, para darle al modelo uno representativo y no el más raro.
    public let importe: Decimal
    public let movimientos: [UUID]
}

/// Agrupa los gastos sin categoría por comercio. Importar varios años deja miles de
/// transacciones pendientes, pero de unos pocos cientos de comercios: se hace una petición
/// al modelo por comercio distinto, no una por transacción.
public enum PendientesDeCategoria {
    /// Cuántos comercios se preguntan como mucho de una vez. El resto espera a la siguiente tanda.
    public static let topePorTanda = 60

    public static func clave(_ comercio: String) -> String {
        Texto.plegado(comercio)
    }

    /// Un grupo por comercio distinto. Primero los comercios con más pendientes (una sola
    /// respuesta ordena más transacciones); a igualdad, en el orden en que llegaron. Los que
    /// no tienen comercio no se pueden preguntar y no entran.
    public static func grupos(_ pendientes: [PendienteDeCategoria]) -> [GrupoPorCategorizar] {
        var orden: [String] = []
        var porClave: [String: [PendienteDeCategoria]] = [:]
        for pendiente in pendientes {
            let clave = clave(pendiente.comercio)
            guard !clave.isEmpty else { continue }
            if porClave[clave] == nil { orden.append(clave) }
            porClave[clave, default: []].append(pendiente)
        }
        let grupos = orden.enumerated().compactMap { posicion, clave -> (posicion: Int, grupo: GrupoPorCategorizar)? in
            guard let suyos = porClave[clave], let primero = suyos.first else { return nil }
            let importes = suyos.map(\.importe).sorted()
            return (posicion, GrupoPorCategorizar(
                clave: clave, comercio: primero.comercio, importe: importes[importes.count / 2],
                movimientos: suyos.map(\.id)))
        }
        return grupos
            .sorted { a, b in
                (b.grupo.movimientos.count, a.posicion) < (a.grupo.movimientos.count, b.posicion)
            }
            .map(\.grupo)
    }
}
