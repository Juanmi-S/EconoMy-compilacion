import EconoMyCore
import Foundation
import SwiftData

/// Guarda una aportación a la cuenta compartida.
@MainActor
enum Aportaciones {

    /// La tuya sale de una de tus cuentas (un gasto con la categoría `categoriaID`) y entra en
    /// la compartida; la de tu pareja solo entra en la compartida.
    ///
    /// Si el extracto ya trajo alguno de esos dos movimientos, no se crea otro: se marca el que
    /// ya estaba. Si no, la aportación contaría dos veces.
    static func registrar(
        importe: Decimal, fecha: Date, aportante: Aportante, compartida: Cuenta, origenID: UUID?,
        categoriaID: UUID?, en contexto: ModelContext
    ) throws {
        // Solo las de las dos cuentas implicadas: `yaEnElExtracto` mira únicamente movimientos
        // de la cuenta que se le pide (la de origen y la compartida).
        var cargados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>(predicate: Consultas.deLaCuenta(compartida.id)))
        if let origenID, origenID != compartida.id {
            cargados += try contexto.fetch(FetchDescriptor<MovimientoGuardado>(predicate: Consultas.deLaCuenta(origenID)))
        }
        let guardados = cargados
        let movimientos = guardados.map(\.nucleo)
        func guardado(_ movimiento: Movimiento?) -> MovimientoGuardado? {
            guard let movimiento else { return nil }
            return guardados.first { $0.id == movimiento.id }
        }

        if aportante == .yo, let origenID {
            let salida = guardado(CuentasCompartidas.yaEnElExtracto(
                importe: -importe, fecha: fecha, cuentaID: origenID, movimientos: movimientos))
            if let salida {
                salida.categoriaID = categoriaID
                salida.origenCategoria = .usuario
            } else {
                contexto.insert(MovimientoGuardado(Movimiento(
                    fecha: fecha, importe: -importe, comercio: "Aportación a \(compartida.nombre)",
                    origen: .manual, cuentaID: origenID, categoriaID: categoriaID, origenCategoria: .usuario)))
            }
        }

        let entrada = guardado(CuentasCompartidas.yaEnElExtracto(
            importe: importe, fecha: fecha, cuentaID: compartida.id, movimientos: movimientos))
        if let entrada {
            entrada.aportante = aportante
        } else {
            contexto.insert(MovimientoGuardado(Movimiento(
                fecha: fecha, importe: importe,
                comercio: aportante == .yo ? "Tu aportación" : "Aportación de tu pareja",
                origen: .manual, cuentaID: compartida.id, aportante: aportante)))
        }

        do {
            try contexto.save()
        } catch {
            contexto.rollback()
            throw error
        }
    }
}
