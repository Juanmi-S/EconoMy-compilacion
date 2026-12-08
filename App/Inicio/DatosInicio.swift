import Charts
import EconoMyCore
import SwiftData
import SwiftUI

/// Todo lo que calcula Inicio, a partir de los tipos del núcleo.
struct DatosInicio {
    let patrimonio: Decimal
    let evolucion: [PuntoPatrimonio]
    let resumenActual: ResumenMes
    let resumenAnterior: ResumenMes
    let saldos: [UUID: Decimal]

    init(
        cuentas todas: [Cuenta], movimientos todos: [Movimiento], categorias: [Categoria],
        cartera: DatosCartera = .vacia, hoy: Date = .now
    ) {
        // Saldos de todas las cuentas (también las compartidas, que se ven aparte), con lo que
        // valen sus inversiones…
        // Los saldos por día se preparan una sola vez: el saldo de cada cuenta, el patrimonio y
        // los doce puntos de su evolución salen de la misma tabla, sin recorrer 20.000 veces las
        // transacciones.
        let tabla = SaldosAlDia(cuentas: todas, movimientos: todos)
        let saldosPorCuenta: [(UUID, Decimal)] = todas.map {
            ($0.id, Saldos.saldo(de: $0, saldos: tabla, cartera: cartera, al: hoy))
        }
        saldos = Dictionary(saldosPorCuenta, uniquingKeysWith: { primero, _ in primero })
        // …pero el patrimonio y el mes solo con lo personal.
        let (cuentas, movimientos) = CuentasCompartidas.personales(cuentas: todas, movimientos: todos)
        let mesActual = Mes(contiene: hoy)
        patrimonio = Saldos.patrimonioNeto(cuentas: cuentas, saldos: tabla, cartera: cartera, al: hoy)
        resumenActual = CalculadoraDelMes.resumen(de: mesActual, movimientos: movimientos, categorias: categorias)
        resumenAnterior = CalculadoraDelMes.resumen(de: mesActual.anterior, movimientos: movimientos, categorias: categorias)

        // Hasta 12 meses, empezando en el mes de la cuenta más antigua.
        let primerMes = cuentas.map(\.fechaSaldoInicial).min().map { Mes(contiene: $0) } ?? mesActual
        var meses: [Mes] = []
        var mes = mesActual
        while meses.count < 12 && mes >= primerMes {
            meses.insert(mes, at: 0)
            mes = mes.anterior
        }
        evolucion = meses.map { mes in
            let finDeMes = min(hoy, mes.siguiente.inicio().addingTimeInterval(-1))
            return PuntoPatrimonio(
                fecha: mes.mitad,
                valor: Saldos.patrimonioNeto(cuentas: cuentas, saldos: tabla, cartera: cartera, al: finDeMes))
        }
    }
}
