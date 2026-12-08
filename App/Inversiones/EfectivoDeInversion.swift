import EconoMyCore
import Foundation

/// El efectivo de una cuenta de inversión: su saldo más lo que han movido sus operaciones. Solo
/// depende de las transacciones de esa cuenta, así que la cartera carga solo esas, y se guarda
/// en una `Memoria` para no repetirlo cada vez que la pantalla se vuelve a dibujar.
enum EfectivoDeInversion {

    static func calcular(cuenta: Cuenta, movimientos: [Movimiento], datos: DatosCartera, hoy: Date) -> Decimal {
        Saldos.saldo(de: cuenta, movimientos: movimientos, al: hoy)
            + Cartera.efectoEnCaja(de: cuenta, datos: datos, al: hoy)
    }

    /// `nil` si no se mira una cuenta concreta o la cuenta ya no existe.
    @MainActor
    static func de(
        cuenta: CuentaGuardada?, movimientos: [MovimientoGuardado], datos: DatosCartera, hoy: Date = .now,
        memoria: Memoria<Decimal?>
    ) -> Decimal? {
        guard let cuenta else { return nil }
        let propia = cuenta.nucleo
        let propios: [Movimiento] = movimientos.filter { $0.cuentaID == cuenta.id }.map(\.nucleo)
        let firma = Firma.de(
            Calendar.madrid.startOfDay(for: hoy), propia, propios, datos.activos, datos.operaciones, datos.precios)
        return memoria.valor(firma: firma) {
            calcular(cuenta: propia, movimientos: propios, datos: datos, hoy: hoy)
        }
    }
}
