import EconoMyCore
import Foundation
import SwiftData

/// Las tarjetas con las que se ha pagado con Apple Pay y que no son de ninguna cuenta. Sus
/// pagos se apuntan sin cuenta; al abrirse, la app pide asociar la tarjeta (Flujo).
@MainActor
enum TarjetasPendientes {
    /// Las tarjetas por las que el usuario ha dicho que no se le pregunte (por su clave).
    nonisolated static let claveDescartadas = "tarjetasQueNoSePreguntan"

    static func descartadas(en ajustes: UserDefaults = .standard) -> Set<String> {
        Set(ajustes.stringArray(forKey: claveDescartadas) ?? [])
    }

    static func noPreguntar(por tarjeta: TarjetaSinAsociar, en ajustes: UserDefaults = .standard) {
        ajustes.set(descartadas(en: ajustes).union([tarjeta.id]).sorted(), forKey: claveDescartadas)
    }

    /// Los pagos con Apple Pay que siguen sin cuenta.
    private static func pagosSinCuenta(en contexto: ModelContext) -> [MovimientoGuardado] {
        let applePay = OrigenMovimiento.applePay.rawValue
        return contexto.leer(FetchDescriptor<MovimientoGuardado>(
            predicate: #Predicate<MovimientoGuardado> { $0.origenRaw == applePay && $0.cuentaID == nil }))
    }

    /// Al abrirse la app. Los pagos cuya tarjeta ya es de una cuenta (se asoció después, en
    /// Ajustes) pasan a ella, y se devuelven las tarjetas por las que queda preguntar, de la
    /// del pago más reciente a la más antigua.
    static func revisar(en contexto: ModelContext, ajustes: UserDefaults = .standard) -> [TarjetaSinAsociar] {
        let guardados = pagosSinCuenta(en: contexto)
        guard !guardados.isEmpty else { return [] }
        let cuentas = contexto.leer(FetchDescriptor<CuentaGuardada>()).map(\.nucleo)

        let destino = TarjetasSinAsociar.porAsignar(movimientos: guardados.map(\.nucleo), cuentas: cuentas)
        if !destino.isEmpty {
            for guardado in guardados {
                if let cuentaID = destino[guardado.id] { guardado.cuentaID = cuentaID }
            }
            guard contexto.guardar() else { return [] }
        }
        return TarjetasSinAsociar.pendientes(
            movimientos: guardados.map(\.nucleo), cuentas: cuentas, descartadas: descartadas(en: ajustes))
    }

    /// Asocia la tarjeta a la cuenta y le pasa sus pagos sin cuenta. Devuelve si se ha guardado.
    @discardableResult
    static func asociar(_ tarjeta: TarjetaSinAsociar, a cuentaID: UUID, en contexto: ModelContext) -> Bool {
        let busqueda = FetchDescriptor<CuentaGuardada>(predicate: #Predicate<CuentaGuardada> { $0.id == cuentaID })
        // La cuenta puede haberse borrado o archivado con la hoja abierta.
        guard let cuenta = contexto.leer(busqueda).first, !cuenta.archivada else { return false }

        cuenta.tarjetas = TarjetasSinAsociar.asociar(tarjeta.nombre, a: cuenta.nucleo).tarjetas
        for pago in pagosSinCuenta(en: contexto) {
            if let nombre = pago.tarjeta, TarjetasSinAsociar.clave(nombre) == tarjeta.id {
                pago.cuentaID = cuentaID
            }
        }
        return contexto.guardar()
    }

    /// Lo que dice la hoja: con qué tarjeta se ha pagado y qué pasa al elegir la cuenta.
    static func explicacion(_ tarjeta: TarjetaSinAsociar) -> String {
        let uno = tarjeta.pagos.count == 1
        let pagos = uno ? "un pago" : "\(tarjeta.pagos.count) pagos"
        return "Has hecho \(pagos) con Apple Pay con la tarjeta «\(tarjeta.nombre)», y EconoMy no sabe de qué cuenta es. "
            + "Elige la cuenta: la tarjeta queda asociada a ella y \(uno ? "el pago pasa" : "sus pagos pasan") a esa cuenta."
    }
}
