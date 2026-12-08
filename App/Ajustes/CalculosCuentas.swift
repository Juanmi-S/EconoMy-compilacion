import EconoMyCore
import Foundation

/// El saldo de cada cuenta de la pantalla «Cuentas y tarjetas». Se guarda en una `Memoria` y
/// solo se repite cuando cambian los datos.
struct CalculosCuentas {
    let saldos: [UUID: Decimal]

    init(cuentas: [Cuenta], movimientos: [Movimiento], cartera: DatosCartera, hoy: Date) {
        // El saldo se calcula igual que en Inicio: el efectivo y lo que valen las inversiones de la cuenta.
        let tabla = SaldosAlDia(cuentas: cuentas, movimientos: movimientos)
        let saldosPorCuenta: [(UUID, Decimal)] = cuentas.map { cuenta in
            (cuenta.id, Saldos.saldo(de: cuenta, saldos: tabla, cartera: cartera, al: hoy))
        }
        saldos = Dictionary(saldosPorCuenta, uniquingKeysWith: { primero, _ in primero })
    }
}

extension CalculosCuentas {
    /// Los saldos, repetidos solo si ha cambiado algo de lo que dependen.
    ///
    /// La firma incluye todo lo que lee el cálculo: el día de hoy (el saldo es el de hoy), las
    /// cuentas (saldo y fecha de partida, archivadas), las transacciones y la cartera (activos,
    /// operaciones y precios: una cuenta de inversión vale su efectivo más sus inversiones). La
    /// cartera no tiene valor de serie a propósito: sin ella, esa cuenta enseñaba solo su efectivo.
    @MainActor
    static func de(
        cuentas: [CuentaGuardada], movimientos: [MovimientoGuardado],
        activos: [ActivoGuardado], operaciones: [OperacionGuardada], precios: [PrecioGuardado],
        hoy: Date = .now, memoria: Memoria<CalculosCuentas>
    ) -> CalculosCuentas {
        let nucleo = (cuentas: cuentas.map(\.nucleo), movimientos: movimientos.map(\.nucleo))
        let cartera = DatosCartera(
            activos: activos.map(\.nucleo), operaciones: operaciones.map(\.nucleo), precios: precios.map(\.nucleo))
        let firma = Firma.de(
            Calendar.madrid.startOfDay(for: hoy), nucleo.cuentas, nucleo.movimientos,
            cartera.activos, cartera.operaciones, cartera.precios)
        return memoria.valor(firma: firma) {
            CalculosCuentas(cuentas: nucleo.cuentas, movimientos: nucleo.movimientos, cartera: cartera, hoy: hoy)
        }
    }
}
