import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 6.1 (B8): un traspaso apuntado a mano entre dos cuentas tuyas, en el almacén.
@MainActor
@Suite("Traspasos apuntados a mano")
struct TraspasosTests {
    private let dia = Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12)) ?? .now
    private let inicio = Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: 1)) ?? .now

    private struct Datos {
        let contexto: ModelContext
        let banco: Cuenta
        let broker: Cuenta
        let conjunta: Cuenta
    }

    private func datosDePrueba() throws -> Datos {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let banco = Cuenta(nombre: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: inicio)
        let broker = Cuenta(nombre: "Bróker Norte", tipo: .inversion, saldoInicial: 500, fechaSaldoInicial: inicio)
        let conjunta = Cuenta(nombre: "Conjunta", saldoInicial: 300, fechaSaldoInicial: inicio, compartida: true)
        for (orden, cuenta) in [banco, broker, conjunta].enumerated() {
            contexto.insert(CuentaGuardada(cuenta, orden: orden))
        }
        contexto.insert(MovimientoGuardado(Movimiento(
            fecha: dia, importe: -42, comercio: "Super La Plaza", cuentaID: banco.id)))
        try contexto.save()
        return Datos(contexto: contexto, banco: banco, broker: broker, conjunta: conjunta)
    }

    private func movimientos(_ contexto: ModelContext) throws -> [Movimiento] {
        try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
    }

    private func saldo(_ cuenta: Cuenta, _ contexto: ModelContext) throws -> Decimal {
        Saldos.saldo(de: cuenta, movimientos: try movimientos(contexto), al: dia.addingTimeInterval(20 * 24 * 3600))
    }

    @Test("Apuntar un traspaso guarda sus dos lados enlazados, mueve los dos saldos y no toca gastos ni ingresos")
    func apuntar() throws {
        let datos = try datosDePrueba()
        let mes = Mes(contiene: dia)
        let antes = CalculadoraDelMes.resumen(de: mes, movimientos: try movimientos(datos.contexto))

        let problema = Traspasos.apuntar(
            importe: 200, fecha: dia, origen: datos.banco, destino: datos.broker, nota: "Para el fondo", en: datos.contexto)
        #expect(problema == nil)
        #expect(!datos.contexto.hasChanges)

        let guardados = try datos.contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        let salida = try #require(guardados.first { $0.comercio == "Traspaso a Bróker Norte" })
        let entrada = try #require(guardados.first { $0.comercio == "Traspaso desde Banco Azul" })
        #expect(guardados.count == 3)
        #expect(salida.transferenciaPar == entrada.id && entrada.transferenciaPar == salida.id)
        #expect(salida.traspasoManual && entrada.traspasoManual)
        #expect(salida.importe == -200 && entrada.importe == 200)
        #expect(salida.nota == "Para el fondo")

        let despues = CalculadoraDelMes.resumen(de: mes, movimientos: try movimientos(datos.contexto))
        #expect(despues.gastos == antes.gastos)
        #expect(despues.ingresos == antes.ingresos)
        #expect(try saldo(datos.banco, datos.contexto) == 758)
        #expect(try saldo(datos.broker, datos.contexto) == 700)
    }

    @Test("Un traspaso que no se puede apuntar dice por qué y no guarda nada")
    func noSePuede() throws {
        let datos = try datosDePrueba()
        let aLaConjunta = Traspasos.apuntar(
            importe: 50, fecha: dia, origen: datos.banco, destino: datos.conjunta, nota: "", en: datos.contexto)
        #expect(aLaConjunta == .cuentaCompartida)
        let aLaMisma = Traspasos.apuntar(
            importe: 50, fecha: dia, origen: datos.banco, destino: datos.banco, nota: "", en: datos.contexto)
        #expect(aLaMisma == .mismaCuenta)
        let sinImporte = Traspasos.apuntar(
            importe: 0, fecha: dia, origen: datos.banco, destino: datos.broker, nota: "", en: datos.contexto)
        #expect(sinImporte == .importe)
        #expect(try datos.contexto.fetchCount(FetchDescriptor<MovimientoGuardado>()) == 1)
    }

    @Test("Abrir cualquiera de los dos lados da el traspaso entero, y cambiarlo cambia los dos")
    func cambiar() throws {
        let datos = try datosDePrueba()
        Traspasos.apuntar(importe: 200, fecha: dia, origen: datos.banco, destino: datos.broker, nota: "", en: datos.contexto)
        let guardados = try datos.contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        let entrada = try #require(guardados.first { $0.importe == 200 })
        let salida = try #require(guardados.first { $0.importe == -200 })

        // Desde la entrada o desde la salida, los lados son los mismos.
        let desdeLaEntrada = try #require(Traspasos.lados(de: entrada, en: datos.contexto))
        let desdeLaSalida = try #require(Traspasos.lados(de: salida, en: datos.contexto))
        #expect(desdeLaEntrada.salida.id == salida.id && desdeLaEntrada.entrada.id == entrada.id)
        #expect(desdeLaSalida.salida.id == salida.id && desdeLaSalida.entrada.id == entrada.id)

        let otroDia = dia.addingTimeInterval(2 * 24 * 3600)
        let problema = Traspasos.cambiar(
            desdeLaEntrada, importe: 350, fecha: otroDia, origen: datos.banco, destino: datos.broker,
            nota: "Corregido", en: datos.contexto)
        #expect(problema == nil)
        #expect(salida.importe == -350 && entrada.importe == 350)
        #expect(salida.fecha == otroDia && entrada.fecha == otroDia)
        #expect(salida.nota == "Corregido" && entrada.nota == "Corregido")
        #expect(try saldo(datos.banco, datos.contexto) == 608)
        #expect(try saldo(datos.broker, datos.contexto) == 850)
        #expect(try datos.contexto.fetchCount(FetchDescriptor<MovimientoGuardado>()) == 3)

        // Un cambio que no se puede no toca nada.
        let malo = Traspasos.cambiar(
            desdeLaEntrada, importe: 350, fecha: otroDia, origen: datos.banco, destino: datos.banco, nota: "",
            en: datos.contexto)
        #expect(malo == .mismaCuenta)
        #expect(entrada.cuentaID == datos.broker.id)
    }

    @Test("Un gasto normal, o un traspaso que encontró la importación, no se abren como traspaso a mano")
    func soloLosApuntadosAMano() throws {
        let datos = try datosDePrueba()
        let gasto = try #require(try datos.contexto.fetch(FetchDescriptor<MovimientoGuardado>()).first)
        #expect(Traspasos.lados(de: gasto, en: datos.contexto) == nil)

        let idSalida = UUID()
        let idEntrada = UUID()
        let salida = MovimientoGuardado(Movimiento(
            id: idSalida, fecha: dia, importe: -80, conceptoOriginal: "TRANSFERENCIA", origen: .importacion,
            cuentaID: datos.banco.id, transferenciaPar: idEntrada))
        datos.contexto.insert(salida)
        datos.contexto.insert(MovimientoGuardado(Movimiento(
            id: idEntrada, fecha: dia, importe: 80, conceptoOriginal: "TRANSFERENCIA", origen: .importacion,
            cuentaID: datos.broker.id, transferenciaPar: idSalida)))
        try datos.contexto.save()
        #expect(Traspasos.lados(de: salida, en: datos.contexto) == nil)
    }

    @Test("Borrar el traspaso borra sus dos lados y los saldos vuelven a como estaban")
    func borrar() throws {
        let datos = try datosDePrueba()
        Traspasos.apuntar(importe: 200, fecha: dia, origen: datos.banco, destino: datos.broker, nota: "", en: datos.contexto)
        let lados = Set(try datos.contexto.fetch(FetchDescriptor<MovimientoGuardado>())
            .filter(\.traspasoManual).map(\.id))
        #expect(lados.count == 2)

        Borrador.borrar(movimientos: lados, en: datos.contexto)
        #expect(try datos.contexto.fetchCount(FetchDescriptor<MovimientoGuardado>()) == 1)
        #expect(try saldo(datos.banco, datos.contexto) == 958)
        #expect(try saldo(datos.broker, datos.contexto) == 500)
    }

    @Test("Solo se ofrecen las cuentas tuyas sin archivar")
    func cuentasPosibles() throws {
        let datos = try datosDePrueba()
        let vieja = Cuenta(nombre: "Vieja", saldoInicial: 0, fechaSaldoInicial: inicio, archivada: true)
        datos.contexto.insert(CuentaGuardada(vieja, orden: 3))
        try datos.contexto.save()
        let cuentas = try datos.contexto.fetch(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        #expect(Traspasos.cuentasPosibles(cuentas).map(\.nombre) == ["Banco Azul", "Bróker Norte"])
    }
}
