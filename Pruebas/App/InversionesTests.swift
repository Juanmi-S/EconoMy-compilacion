import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Auditoría: reactivar un plan apuntaba de golpe las aportaciones de la pausa, se podía vender
/// más de lo que había y los precios muy bajos se enseñaban como cero.
@MainActor
@Suite("Inversiones: planes, ventas y precios")
struct InversionesTests {
    private let activo = Activo(nombre: "ETF de prueba", tipo: .etf)

    private func dia(_ año: Int, _ mes: Int, _ dia: Int, hora: Int = 12) -> Date {
        Calendar.madrid.date(from: DateComponents(year: año, month: mes, day: dia, hour: hora)) ?? .now
    }

    private func operacion(_ tipo: TipoOperacion, _ cantidad: Decimal, _ fecha: Date) -> Operacion {
        Operacion(activoID: activo.id, fecha: fecha, tipo: tipo, cantidad: cantidad, precio: 10)
    }

    @Test("Un plan en pausa desde mayo y reanudado en diciembre no apunta nada de la pausa")
    func planReanudado() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        contexto.insert(ActivoGuardado(activo))
        let plan = PlanGuardado(PlanDeInversion(
            activoID: activo.id, importe: 100, dia: 1, inicio: dia(2026, 1, 1), activo: false,
            generadoHasta: dia(2026, 5, 15)))
        contexto.insert(plan)
        try contexto.save()

        // Se reanuda sin que la app se haya abierto durante la pausa.
        ServicioInversiones.poner(plan, enMarcha: true, hoy: dia(2026, 12, 4))
        #expect(plan.activo)
        ServicioInversiones.generarAportaciones(contexto: contexto, hoy: dia(2026, 12, 4, hora: 18))
        #expect(try contexto.fetchCount(FetchDescriptor<OperacionGuardada>()) == 0)

        // La siguiente fecha del plan sí crea su compra por confirmar.
        ServicioInversiones.generarAportaciones(contexto: contexto, hoy: dia(2027, 1, 2))
        let creadas = try contexto.fetch(FetchDescriptor<OperacionGuardada>())
        #expect(creadas.map(\.fecha) == [dia(2027, 1, 1)])
        #expect(creadas.first?.estado == .pendiente)
    }

    @Test("Pausar y seguir con el plan activo no cambia la fecha hasta la que se ha generado")
    func ponerSinReanudar() {
        let generado = dia(2026, 11, 20)
        let plan = PlanGuardado(PlanDeInversion(
            activoID: activo.id, importe: 100, dia: 1, inicio: dia(2026, 1, 1), generadoHasta: generado))
        ServicioInversiones.poner(plan, enMarcha: true, hoy: dia(2026, 12, 4))
        #expect(plan.generadoHasta == generado)
        ServicioInversiones.poner(plan, enMarcha: false, hoy: dia(2026, 12, 4))
        #expect(!plan.activo)
        #expect(plan.generadoHasta == generado)
    }

    @Test("Vender más de lo que hay: el motivo dice cuántas tenías")
    func motivoParaNoGuardar() {
        let compra = operacion(.compra, 10, dia(2026, 1, 10))
        let venta = operacion(.venta, 15, dia(2026, 6, 10))
        #expect(ServicioInversiones.motivoParaNoGuardar(venta, entre: [compra])
            == "El 10 jun 2026 tenías 10 participaciones: no puedes vender 15.")
        #expect(ServicioInversiones.motivoParaNoGuardar(operacion(.venta, 1, dia(2026, 1, 5)), entre: [compra])
            == "El 5 ene 2026 no tenías participaciones que vender.")
        #expect(ServicioInversiones.motivoParaNoGuardar(operacion(.venta, 10, dia(2026, 6, 10)), entre: [compra]) == nil)

        // Bajar una compra que ya tiene una venta detrás.
        let buena = operacion(.venta, 8, dia(2026, 6, 10))
        var menor = compra
        menor.cantidad = 5
        #expect(ServicioInversiones.motivoParaNoGuardar(menor, entre: [compra, buena])
            == "Con este cambio, la venta del 10 jun 2026 se quedaría sin participaciones: vende 8 y habría 5.")
    }

    @Test("Borrar una compra que deja una venta en el aire no se puede")
    func motivoParaNoBorrar() {
        let compra = operacion(.compra, 10, dia(2026, 1, 10))
        let venta = operacion(.venta, 8, dia(2026, 6, 10))
        #expect(ServicioInversiones.motivoParaNoBorrar([compra.id], de: activo.id, entre: [compra, venta])
            == "La venta del 10 jun 2026 se quedaría sin participaciones. Corrige o borra antes esa venta.")
        #expect(ServicioInversiones.motivoParaNoBorrar([venta.id], de: activo.id, entre: [compra, venta]) == nil)
    }

    @Test("Un precio muy bajo se guarda y se enseña con sus cifras")
    func precioMuyBajo() throws {
        let precio = try #require(LectorDeImportes.tecleado("0,000012"))
        #expect(Formato.precio(precio) == "0,000012\u{00A0}€")
        #expect(Formato.precio(Decimal(string: "125.82") ?? 0) == "125,82\u{00A0}€")

        // Y sobrevive a la base de datos.
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        contexto.insert(OperacionGuardada(Operacion(
            activoID: activo.id, fecha: dia(2026, 1, 10), tipo: .compra, cantidad: 10_000_000, precio: precio)))
        try contexto.save()
        let leida = try #require(try contexto.fetch(FetchDescriptor<OperacionGuardada>()).first)
        #expect(leida.precio == precio)
        #expect(leida.nucleo.bruto == 120)
    }
}
