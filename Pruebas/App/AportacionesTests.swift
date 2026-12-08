import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Auditoría: la aportación apuntada a mano contaba dos veces si el extracto ya había traído
/// esa transferencia.
@MainActor
@Suite("Aportaciones a la cuenta compartida")
struct AportacionesTests {
    private let nomina = Cuenta(nombre: "Nómina", fechaSaldoInicial: AportacionesTests.dia(1))
    private let conjunta = Cuenta(nombre: "Compartida", fechaSaldoInicial: AportacionesTests.dia(1), compartida: true)
    private let gastosDeCasa = UUID()

    nonisolated private static func dia(_ numero: Int, hora: Int = 12) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: numero, hour: hora)) ?? .now
    }

    private func preparar(_ movimientos: [Movimiento] = []) throws -> ModelContext {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        contexto.insert(CuentaGuardada(nomina))
        contexto.insert(CuentaGuardada(conjunta, orden: 1))
        for movimiento in movimientos { contexto.insert(MovimientoGuardado(movimiento)) }
        try contexto.save()
        return contexto
    }

    private func delBanco(_ importe: Decimal, _ concepto: String, dia: Int, cuenta: Cuenta) -> Movimiento {
        Conciliador.movimiento(
            desde: LineaExtracto(fecha: Self.dia(dia), importe: importe, concepto: concepto), cuentaID: cuenta.id)
    }

    private func resumen(_ contexto: ModelContext) throws -> ResumenCompartido {
        let movimientos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
        return CuentasCompartidas.resumen(
            de: conjunta, mes: Mes(año: 2026, numero: 11), movimientos: movimientos, categorias: [])
    }

    @Test("Sin extracto, tu aportación crea la salida de tu cuenta y la entrada en la compartida")
    func sinExtracto() throws {
        let contexto = try preparar()
        try Aportaciones.registrar(
            importe: 600, fecha: Self.dia(2, hora: 9), aportante: .yo, compartida: conjunta,
            origenID: nomina.id, categoriaID: gastosDeCasa, en: contexto)

        let guardados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(guardados.count == 2)
        let salida = try #require(guardados.first { $0.cuentaID == nomina.id })
        #expect(salida.importe == -600)
        #expect(salida.categoriaID == gastosDeCasa)
        #expect(salida.origenCategoria == .usuario)
        let entrada = try #require(guardados.first { $0.cuentaID == conjunta.id })
        #expect(entrada.importe == 600)
        #expect(entrada.aportante == .yo)
        #expect(try resumen(contexto).aportacionPropia == 600)
    }

    @Test("Si el extracto ya trajo la transferencia, se marca esa y no se crea otra")
    func conElExtractoDelante() throws {
        let salidaDelBanco = delBanco(-600, "TRANSFERENCIA A CUENTA COMPARTIDA", dia: 2, cuenta: nomina)
        let entradaDelBanco = delBanco(600, "TRANSFERENCIA DE PERSONA DE PRUEBA", dia: 3, cuenta: conjunta)
        let contexto = try preparar([salidaDelBanco, entradaDelBanco])

        try Aportaciones.registrar(
            importe: 600, fecha: Self.dia(2, hora: 9), aportante: .yo, compartida: conjunta,
            origenID: nomina.id, categoriaID: gastosDeCasa, en: contexto)

        let guardados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(guardados.count == 2)
        let salida = try #require(guardados.first { $0.id == salidaDelBanco.id })
        #expect(salida.categoriaID == gastosDeCasa)
        #expect(salida.origenCategoria == .usuario)
        let entrada = try #require(guardados.first { $0.id == entradaDelBanco.id })
        #expect(entrada.aportante == .yo)
        // Cuenta una vez, no dos.
        #expect(try resumen(contexto).aportacionPropia == 600)
    }

    @Test("La de tu pareja solo toca la cuenta compartida")
    func deTuPareja() throws {
        let contexto = try preparar([delBanco(400, "TRANSFERENCIA DE OTRA PERSONA", dia: 3, cuenta: conjunta)])
        try Aportaciones.registrar(
            importe: 400, fecha: Self.dia(2), aportante: .pareja, compartida: conjunta,
            origenID: nil, categoriaID: nil, en: contexto)
        let guardados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(guardados.count == 1)
        #expect(guardados.first?.aportante == .pareja)
        #expect(try resumen(contexto).aportacionPareja == 400)
    }

    @Test("Apuntada a mano y después importado el extracto: la línea del banco no crea otra")
    func extractoDespues() throws {
        let contexto = try preparar()
        try Aportaciones.registrar(
            importe: 600, fecha: Self.dia(2, hora: 9), aportante: .yo, compartida: conjunta,
            origenID: nomina.id, categoriaID: gastosDeCasa, en: contexto)

        let existentes = try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
        let conciliacion = Conciliador.conciliar(
            [LineaExtracto(fecha: Self.dia(3), importe: 600, concepto: "TRANSFERENCIA DE PERSONA DE PRUEBA")],
            cuentaID: conjunta.id, existentes: existentes)
        #expect(conciliacion.nuevos.isEmpty && conciliacion.dudosas.isEmpty)
        #expect(try Importador.guardar(conciliacion.revisada(), en: contexto) == 0)
        #expect(try contexto.fetchCount(FetchDescriptor<MovimientoGuardado>()) == 2)
        #expect(try resumen(contexto).aportacionPropia == 600)
    }
}
