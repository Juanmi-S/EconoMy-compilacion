import EconoMyCore
import Foundation

/// Lo que calcula la ficha de una cuenta compartida: su saldo, el resumen del mes y cuántas
/// transacciones tiene ese mes. Los tres salen solo de las transacciones de la propia cuenta, así
/// que la ficha carga solo esas. Se guarda en una `Memoria` y solo se repite si cambian los
/// datos, el mes o el día.
struct CalculosCuentaCompartida {
    let resumen: ResumenCompartido
    let saldo: Decimal
    let enElMes: Int

    init(cuenta: Cuenta, mes: Mes, movimientos: [Movimiento], categorias: [Categoria], hoy: Date) {
        resumen = CuentasCompartidas.resumen(de: cuenta, mes: mes, movimientos: movimientos, categorias: categorias)
        saldo = Saldos.saldo(de: cuenta, movimientos: movimientos, al: hoy)
        enElMes = movimientos.count { $0.cuentaID == cuenta.id && mes.contiene($0.fecha) }
    }

    @MainActor
    static func de(
        cuenta: CuentaGuardada, mes: Mes, movimientos: [MovimientoGuardado], categorias: [CategoriaGuardada],
        hoy: Date = .now, memoria: Memoria<CalculosCuentaCompartida>
    ) -> CalculosCuentaCompartida {
        let propia = cuenta.nucleo
        let delNucleo = movimientos.map(\.nucleo)
        let categoriasDelNucleo = categorias.map(\.nucleo)
        let firma = Firma.de(Calendar.madrid.startOfDay(for: hoy), propia, mes, delNucleo, categoriasDelNucleo)
        return memoria.valor(firma: firma) {
            CalculosCuentaCompartida(
                cuenta: propia, mes: mes, movimientos: delNucleo, categorias: categoriasDelNucleo, hoy: hoy)
        }
    }
}
