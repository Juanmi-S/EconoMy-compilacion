import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Auditoría, B8: lo que se pagaba el día de crear la cuenta no bajaba el saldo nunca.
@MainActor
@Suite("Saldo de partida de una cuenta")
struct SaldoDePartidaTests {
    private func momento(_ dia: Int, _ hora: Int, _ minuto: Int = 0) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: dia, hour: hora, minute: minuto)) ?? .now
    }

    @Test("Fechado hoy vale para este momento; otro día, para su cierre; sin cambiar de día, no se toca")
    func instante() {
        let ahora = momento(4, 10)
        // Cuenta nueva con la fecha de hoy (el selector solo enseña el día).
        #expect(FormularioCuenta.instanteDelSaldo(elegido: momento(4, 0, 5), anterior: nil, ahora: ahora) == ahora)
        // Cuenta nueva con el saldo de hace tres días: a cierre de ese día.
        #expect(FormularioCuenta.instanteDelSaldo(elegido: momento(1, 10), anterior: nil, ahora: ahora)
            == momento(2, 0).addingTimeInterval(-1))
        // Editar la cuenta otro día sin cambiar la fecha del saldo no mueve su instante.
        let original = momento(1, 9, 30)
        #expect(FormularioCuenta.instanteDelSaldo(elegido: momento(1, 18), anterior: original, ahora: ahora) == original)
        // Cambiarla a otro día, sí.
        #expect(FormularioCuenta.instanteDelSaldo(elegido: momento(3, 18), anterior: original, ahora: ahora)
            == momento(4, 0).addingTimeInterval(-1))
    }

    @Test("Guardada con su hora, el pago de después baja el saldo y el de antes no")
    func guardadaConSuHora() throws {
        let cuenta = Cuenta(nombre: "Nómina", saldoInicial: 1000, fechaSaldoInicial: momento(4, 10))
        let contenedor = Almacen.crearContenedor(enMemoria: true)
        let escritura = ModelContext(contenedor)
        escritura.insert(CuentaGuardada(cuenta))
        escritura.insert(MovimientoGuardado(Movimiento(
            fecha: momento(4, 8), importe: -4, comercio: "Desayuno", origen: .applePay, cuentaID: cuenta.id)))
        escritura.insert(MovimientoGuardado(Movimiento(
            fecha: momento(4, 11), importe: -3, comercio: "Café", origen: .applePay, cuentaID: cuenta.id)))
        try escritura.save()

        let lectura = ModelContext(contenedor)
        let guardada = try #require(try lectura.fetch(FetchDescriptor<CuentaGuardada>()).first)
        let movimientos = try lectura.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
        #expect(guardada.fechaSaldoInicial == momento(4, 10))
        #expect(Saldos.saldo(de: guardada.nucleo, movimientos: movimientos, al: momento(4, 23)) == 997)
    }
}
