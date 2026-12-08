import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Lo de la auditoría de interfaz que se puede probar sin pantalla: la cabecera de día con año,
/// la pregunta de borrar una cuenta y el aviso de cambios al revisar un ticket.
@MainActor
@Suite("Interfaz: cabeceras de día, borrar cuenta y revisar ticket")
struct InterfazDeAuditoriaTests {
    private func madrid(_ año: Int, _ mes: Int, _ dia: Int, hora: Int = 12) -> Date {
        Calendar.madrid.date(from: DateComponents(year: año, month: mes, day: dia, hour: hora))!
    }

    // MARK: Cabecera de día

    @Test("Hoy y ayer se dicen con su nombre")
    func hoyYAyer() {
        let hoy = madrid(2026, 12, 7)
        #expect(Formato.dia(madrid(2026, 12, 7, hora: 8), hoy: hoy) == "Hoy")
        #expect(Formato.dia(madrid(2026, 12, 6), hoy: hoy) == "Ayer")
    }

    @Test("Un día de este año no lleva año")
    func diaDeEsteAño() {
        let hoy = madrid(2026, 12, 7)
        #expect(Formato.dia(madrid(2026, 11, 30), hoy: hoy) == "Lunes, 30 de noviembre")
    }

    @Test("Un día de otro año lleva el año")
    func diaDeOtroAño() {
        let hoy = madrid(2026, 12, 7)
        #expect(Formato.dia(madrid(2025, 11, 30), hoy: hoy) == "Domingo, 30 de noviembre de 2025")
    }

    @Test("El día después de Nochevieja, ayer es de otro año y sigue siendo «Ayer»")
    func ayerDeOtroAño() {
        let hoy = madrid(2027, 1, 1)
        #expect(Formato.dia(madrid(2026, 12, 31), hoy: hoy) == "Ayer")
        #expect(Formato.dia(madrid(2026, 12, 30), hoy: hoy) == "Miércoles, 30 de diciembre de 2026")
    }

    // MARK: Pregunta de borrar una cuenta

    @Test("La pregunta de borrar una cuenta lleva su nombre")
    func preguntaDeCuenta() {
        let pregunta = PreguntaDeBorrado.cuenta("Cuenta Azul")
        #expect(pregunta.titulo == "¿Borrar la cuenta «Cuenta Azul»?")
        #expect(pregunta.boton == "Borrar cuenta")
        #expect(pregunta.mensaje == "No tiene transacciones, así que ninguna cambia.")
    }

    @Test("Si hay metas apuntando a la cuenta, se dice que se quedan sin cuenta")
    func preguntaDeCuentaConMetas() {
        #expect(PreguntaDeBorrado.cuenta("Cuenta Azul", metas: 1).mensaje.hasSuffix("Su meta se queda, sin cuenta."))
        #expect(PreguntaDeBorrado.cuenta("Cuenta Azul", metas: 3).mensaje.hasSuffix("Sus 3 metas se quedan, sin cuenta."))
    }

    // MARK: Revisar un ticket

    @Test("Recién leído el ticket no hay nada que perder; corregir algo sí cuenta")
    func cambiosDelTicket() {
        let cuenta = UUID()
        let inicial = ContenidoDeTicketLeido(
            comercio: "Bar Central", fecha: madrid(2026, 12, 1), total: "12,50", cuentaID: cuenta)
        #expect(!DescarteDeCambios.hayCambios(inicial: inicial, actual: inicial))
        #expect(!DescarteDeCambios.hayCambios(inicial: ContenidoDeTicketLeido?.none, actual: inicial))

        var otro = inicial
        otro.total = "13,00"
        #expect(DescarteDeCambios.hayCambios(inicial: inicial, actual: otro))
        otro = inicial
        otro.comercio = "Bar Norte"
        #expect(DescarteDeCambios.hayCambios(inicial: inicial, actual: otro))
        otro = inicial
        otro.fecha = madrid(2026, 12, 2)
        #expect(DescarteDeCambios.hayCambios(inicial: inicial, actual: otro))
    }
}
