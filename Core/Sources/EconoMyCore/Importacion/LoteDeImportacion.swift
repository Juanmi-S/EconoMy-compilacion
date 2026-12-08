import Foundation

/// Una importación de un extracto. Las transacciones que creó llevan su `id` en `lote`, y aquí
/// quedan las que ya estaban y la importación cambió (un pago con Apple Pay que se emparejó con
/// su línea del banco), tal como estaban antes. Con las dos cosas se puede deshacer.
public struct LoteDeImportacion: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    /// Cuándo se importó.
    public var fecha: Date
    public var cuentaID: UUID?
    /// El nombre del archivo, para reconocerlo en la lista.
    public var archivo: String
    /// Cuántas transacciones nuevas creó.
    public var creadas: Int
    /// Las transacciones que ya existían y cambiaron, como estaban antes de importar.
    public var anteriores: [Movimiento]

    public init(
        id: UUID = UUID(), fecha: Date, cuentaID: UUID?, archivo: String = "", creadas: Int = 0, anteriores: [Movimiento] = []
    ) {
        self.id = id
        self.fecha = fecha
        self.cuentaID = cuentaID
        self.archivo = archivo
        self.creadas = creadas
        self.anteriores = anteriores
    }
}

extension LoteDeImportacion {
    /// El lote de una importación que está a punto de guardarse: cuántas transacciones crea y,
    /// de las que ya estaban, las que va a cambiar (las que respalda con una línea del banco y
    /// las que enlaza como traspaso con una nueva), tal como están ahora.
    public static func nuevo(
        id: UUID = UUID(), fecha: Date, cuentaID: UUID?, archivo: String,
        revisada: ImportacionRevisada, traspasos: [ParDeTransferencia], existentes: [Movimiento]
    ) -> LoteDeImportacion {
        var tocados = Set(revisada.respaldar.map(\.movimientoID))
        for par in traspasos {
            tocados.insert(par.salida)
            tocados.insert(par.entrada)
        }
        return LoteDeImportacion(
            id: id, fecha: fecha, cuentaID: cuentaID, archivo: archivo, creadas: revisada.crear.count,
            anteriores: existentes.filter { tocados.contains($0.id) })
    }
}
