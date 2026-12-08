import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Auditoría, B2: importar un extracto no puede ni duplicar lo que ya estaba ni dar por
/// repetida una línea que no lo era. Aquí se comprueba con el almacén de verdad (en memoria).
@MainActor
@Suite("Importar un extracto")
struct ImportacionTests {
    private let contenedor = Almacen.crearContenedor(enMemoria: true)
    private let cuenta = Cuenta(nombre: "Nómina", fechaSaldoInicial: ImportacionTests.dia(1))

    nonisolated private static func dia(_ numero: Int, hora: Int = 12) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: numero, hour: hora)) ?? .now
    }

    private var lineas: [LineaExtracto] {
        [
            LineaExtracto(fecha: Self.dia(1), importe: 1850, concepto: "NOMINA EMPRESA EJEMPLO SL"),
            LineaExtracto(fecha: Self.dia(4), importe: Decimal(-4765) / 100, concepto: "COMPRA TARJ. 5678 SUPER LA PLAZA"),
            LineaExtracto(fecha: Self.dia(5), importe: Decimal(-4890) / 100, concepto: "RECIBO LUZ DEL NORTE"),
        ]
    }

    private func pago(_ comercio: String, importe: Decimal, dia: Int) -> Movimiento {
        Movimiento(
            fecha: Self.dia(dia, hora: 19), importe: importe, conceptoOriginal: comercio.uppercased(),
            comercio: comercio, origen: .applePay, estado: .porRevisar, cuentaID: cuenta.id)
    }

    /// Lo que ve la pantalla de revisión: concilia contra lo que hay guardado.
    private func conciliar(_ lineas: [LineaExtracto], en contexto: ModelContext) throws -> Conciliacion {
        let guardados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        return Conciliador.conciliar(lineas, cuentaID: cuenta.id, existentes: guardados.map(\.nucleo))
    }

    private func preparar(_ pagos: [Movimiento]) throws -> ModelContext {
        let contexto = ModelContext(contenedor)
        contexto.insert(CuentaGuardada(cuenta))
        for pago in pagos { contexto.insert(MovimientoGuardado(pago)) }
        try contexto.save()
        return contexto
    }

    @Test("El pago de Apple Pay y su línea del extracto quedan como una sola transacción, respaldada por el banco")
    func applePayMasExtracto() throws {
        let delSuper = pago("Super La Plaza", importe: Decimal(-4765) / 100, dia: 3)
        let contexto = try preparar([delSuper])

        let conciliacion = try conciliar(lineas, en: contexto)
        let creadas = try Importador.guardar(conciliacion.revisada(), en: contexto)
        #expect(creadas == 2)

        let lectura = ModelContext(contenedor)
        let guardados = try lectura.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(guardados.count == 3)
        let elPago = try #require(guardados.first { $0.id == delSuper.id })
        #expect(elPago.origen == .applePay)
        #expect(elPago.fecha == delSuper.fecha)
        #expect(elPago.banco == lineas[1].apunte)
        #expect(guardados.allSatisfy { $0.banco != nil })
    }

    @Test("Importar dos veces el mismo extracto no añade nada")
    func reimportar() throws {
        let contexto = try preparar([pago("Super La Plaza", importe: Decimal(-4765) / 100, dia: 3)])
        try Importador.guardar(try conciliar(lineas, en: contexto).revisada(), en: contexto)

        let segunda = try conciliar(lineas, en: contexto)
        #expect(segunda.repetidas == 3)
        #expect(segunda.nuevos.isEmpty && segunda.emparejados.isEmpty && segunda.dudosas.isEmpty)
        #expect(try Importador.guardar(segunda.revisada(), en: contexto) == 0)
        #expect(try contexto.fetchCount(FetchDescriptor<MovimientoGuardado>()) == 3)
    }

    @Test("Una posible repetida se importa salvo que digas que es el mismo pago")
    func posibleRepetida() throws {
        let quiosco = pago("Quiosco", importe: -10, dia: 3)
        let linea = LineaExtracto(fecha: Self.dia(4), importe: -10, concepto: "OPERACION 12345")

        // Sin decir nada: se crea, y no se pierde ninguna de las dos.
        let contexto = try preparar([quiosco])
        let conciliacion = try conciliar([linea], en: contexto)
        let dudosa = try #require(conciliacion.dudosas.first)
        #expect(dudosa.movimientoID == quiosco.id)
        #expect(try Importador.guardar(conciliacion.revisada(), en: contexto) == 1)
        #expect(try contexto.fetchCount(FetchDescriptor<MovimientoGuardado>()) == 2)

        // Diciendo que es el mismo pago: no se crea, y el pago queda respaldado por esa línea.
        let otroContenedor = Almacen.crearContenedor(enMemoria: true)
        let otro = ModelContext(otroContenedor)
        otro.insert(CuentaGuardada(cuenta))
        otro.insert(MovimientoGuardado(quiosco))
        try otro.save()
        let guardados = try otro.fetch(FetchDescriptor<MovimientoGuardado>())
        let otraConciliacion = Conciliador.conciliar([linea], cuentaID: cuenta.id, existentes: guardados.map(\.nucleo))
        let suDudosa = try #require(otraConciliacion.dudosas.first)
        #expect(try Importador.guardar(otraConciliacion.revisada(mismas: [suDudosa.id]), en: otro) == 0)
        let despues = try otro.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(despues.count == 1)
        #expect(despues.first?.banco == linea.apunte)
    }

    @Test("Una línea no se da por repetida a costa de una transacción de otro extracto")
    func noRobaUnaImportada() throws {
        let contexto = try preparar([])
        let bizum = LineaExtracto(fecha: Self.dia(27), importe: -50, concepto: "BIZUM A JUAN")
        try Importador.guardar(try conciliar([bizum], en: contexto).revisada(), en: contexto)

        let reintegro = LineaExtracto(fecha: Self.dia(29), importe: -50, concepto: "REINTEGRO CAJERO 1234")
        let segunda = try conciliar([bizum, reintegro], en: contexto)
        #expect(segunda.repetidas == 1)
        #expect(segunda.nuevos.count == 1)
        #expect(try Importador.guardar(segunda.revisada(), en: contexto) == 1)
        #expect(try contexto.fetchCount(FetchDescriptor<MovimientoGuardado>()) == 2)
    }

    /// Auditoría, B3: coincidir en importe y fechas no basta para enlazar un traspaso.
    @Test("Al importar, el traspaso que lo dice se enlaza solo; dos Bizum del mismo importe, no")
    func traspasos() throws {
        let ahorro = Cuenta(nombre: "Ahorro", fechaSaldoInicial: Self.dia(1))
        let entrada = Movimiento(
            fecha: Self.dia(4), importe: 300, conceptoOriginal: "ABONO", comercio: "Abono",
            origen: .importacion, cuentaID: ahorro.id)
        let bizumRecibido = Movimiento(
            fecha: Self.dia(5), importe: 50, conceptoOriginal: "BIZUM DE MARIA REGALO", comercio: "Bizum de Maria",
            origen: .importacion, cuentaID: ahorro.id)
        let contexto = try preparar([entrada, bizumRecibido])
        contexto.insert(CuentaGuardada(ahorro, orden: 1))
        try contexto.save()

        let delBanco = [
            LineaExtracto(fecha: Self.dia(3), importe: -300, concepto: "TRANSFERENCIA A CUENTA AHORRO"),
            LineaExtracto(fecha: Self.dia(3), importe: -50, concepto: "BIZUM A JUAN CENA"),
        ]
        #expect(try Importador.guardar(try conciliar(delBanco, en: contexto).revisada(), en: contexto) == 2)

        let guardados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        let salida = try #require(guardados.first { $0.importe == -300 })
        let suEntrada = try #require(guardados.first { $0.id == entrada.id })
        #expect(salida.transferenciaPar == entrada.id)
        #expect(suEntrada.transferenciaPar == salida.id)
        // Los dos Bizum siguen siendo un gasto y un ingreso.
        #expect(guardados.filter { abs($0.importe) == 50 }.allSatisfy { $0.transferenciaPar == nil })
    }

    @Test("El botón dice lo que va a hacer", arguments: [
        (0, 0, "No hay nada nuevo que importar"),
        (0, 2, "Guardar sin importar nada nuevo"),
        (1, 0, "Importar 1 transacción"),
        (12, 3, "Importar 12 transacciones"),
    ])
    func textoDelBoton(nuevas: Int, yaEstaban: Int, esperado: String) {
        #expect(VistaRevisarImportacion.textoDelBoton(nuevas: nuevas, yaEstaban: yaEstaban) == esperado)
    }
}
