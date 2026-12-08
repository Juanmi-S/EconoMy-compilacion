import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Ficha B2-5a: varias pantallas cargaban todas las transacciones y ahora piden solo las suyas.
/// Cada prueba comprueba dos cosas: que la consulta devuelve exactamente lo que la pantalla
/// necesita y que la cifra que sale con esas es la misma que salía con todas.
@MainActor
@Suite("Pantallas que piden solo lo que necesitan")
struct PantallasConFiltroTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now
    private let noviembre = Mes(año: 2026, numero: 11)
    private let octubre = Mes(año: 2026, numero: 10)
    private let diciembre = Mes(año: 2026, numero: 12)

    private func fecha(_ mes: Int, _ dia: Int, hora: Int = 12) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: mes, day: dia, hour: hora)) ?? .now
    }

    /// Un almacén con tres cuentas (corriente, compartida e inversión), transacciones de varios
    /// meses y categorías, y un activo con una compra.
    private struct Escenario {
        let contexto: ModelContext
        let nomina: Cuenta
        let conjunta: Cuenta
        let inversion: Cuenta
        let categorias: [Categoria]
        let activo: Activo

        func categoria(_ nombre: String) -> UUID {
            categorias.first { $0.nombre == nombre }?.id ?? UUID()
        }

        func guardadas() throws -> [MovimientoGuardado] {
            try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        }

        func todas() throws -> [Movimiento] {
            try guardadas().map(\.nucleo)
        }
    }

    private func montar() throws -> Escenario {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let inicio = fecha(10, 1, hora: 0)
        let nomina = Cuenta(nombre: "Nómina", fechaSaldoInicial: inicio)
        let conjunta = Cuenta(nombre: "Compartida", fechaSaldoInicial: inicio, compartida: true)
        let inversion = Cuenta(nombre: "Inversión", tipo: .inversion, saldoInicial: 1000, fechaSaldoInicial: inicio)
        let categorias = Categoria.iniciales()
        for (orden, cuenta) in [nomina, conjunta, inversion].enumerated() {
            contexto.insert(CuentaGuardada(cuenta, orden: orden))
        }
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }

        let supermercado = categorias.first { $0.nombre == "Supermercado" }?.id
        let vivienda = categorias.first { $0.nombre == "Vivienda" }?.id
        let movimientos: [Movimiento] = [
            // Cuenta corriente: la aportación que sale de ella, gastos de varios meses, uno sin
            // categoría y los dos bordes del mes (el primer instante de noviembre entra, el de
            // diciembre no).
            Movimiento(fecha: fecha(11, 2), importe: -600, comercio: "Aportación", cuentaID: nomina.id, categoriaID: vivienda),
            Movimiento(fecha: fecha(11, 3), importe: -50, comercio: "Súper Uno", cuentaID: nomina.id, categoriaID: supermercado),
            Movimiento(fecha: fecha(10, 15), importe: -20, comercio: "Súper Dos", cuentaID: nomina.id, categoriaID: supermercado),
            Movimiento(fecha: fecha(11, 10), importe: -9, comercio: "Sin clasificar", cuentaID: nomina.id),
            Movimiento(fecha: fecha(12, 1), importe: -30, comercio: "Súper Tres", cuentaID: nomina.id, categoriaID: supermercado),
            Movimiento(fecha: noviembre.inicio(), importe: -7, comercio: "Primer instante", cuentaID: nomina.id, categoriaID: supermercado),
            Movimiento(fecha: diciembre.inicio(), importe: -8, comercio: "Ya es diciembre", cuentaID: nomina.id, categoriaID: supermercado),
            // Cuenta compartida: dos aportaciones, gastos del mes y uno del mes anterior.
            Movimiento(fecha: fecha(11, 2), importe: 600, comercio: "Tu aportación", cuentaID: conjunta.id, aportante: .yo),
            Movimiento(fecha: fecha(11, 3), importe: 400, comercio: "Aportación de tu pareja", cuentaID: conjunta.id, aportante: .pareja),
            Movimiento(fecha: fecha(11, 10), importe: -80, comercio: "Súper Compartido", cuentaID: conjunta.id, categoriaID: supermercado),
            Movimiento(fecha: fecha(11, 12), importe: -200, comercio: "Alquiler", cuentaID: conjunta.id, categoriaID: vivienda),
            Movimiento(fecha: fecha(10, 20), importe: -15, comercio: "Súper Viejo", cuentaID: conjunta.id, categoriaID: supermercado),
            // Cuenta de inversión.
            Movimiento(fecha: fecha(11, 5), importe: -100, comercio: "Comisión", cuentaID: inversion.id)
        ]
        for movimiento in movimientos { contexto.insert(MovimientoGuardado(movimiento)) }

        let activo = Activo(nombre: "Fondo de prueba", tipo: .fondo, cuentaID: inversion.id)
        contexto.insert(ActivoGuardado(activo))
        contexto.insert(OperacionGuardada(Operacion(
            activoID: activo.id, fecha: fecha(11, 6), tipo: .compra, cantidad: 10, precio: 20)))
        try contexto.save()
        return Escenario(
            contexto: contexto, nomina: nomina, conjunta: conjunta, inversion: inversion,
            categorias: categorias, activo: activo)
    }

    private func ids(_ contexto: ModelContext, _ filtro: Predicate<MovimientoGuardado>) throws -> Set<UUID> {
        Set(try contexto.fetch(FetchDescriptor<MovimientoGuardado>(predicate: filtro)).map(\.id))
    }

    // MARK: Entre dos fechas, con y sin categoría

    @Test("Entre dos fechas y de una categoría: lo mismo que filtrar a mano, con sus bordes")
    func fechasYCategoria() throws {
        let e = try montar()
        let todas = try e.todas()
        let supermercado = e.categoria("Supermercado")
        let desde = noviembre.inicio()
        let hasta = noviembre.siguiente.inicio()

        let leidas = try ids(e.contexto, Consultas.entre(desde, hasta, categoria: supermercado))
        let esperadas = Set(todas.filter { $0.categoriaID == supermercado && $0.fecha >= desde && $0.fecha < hasta }.map(\.id))
        #expect(leidas == esperadas)
        #expect(!leidas.isEmpty)
        #expect(leidas.count < todas.filter { $0.categoriaID == supermercado }.count)
        let comercios = Set(todas.filter { leidas.contains($0.id) }.map(\.comercio))
        #expect(comercios.contains("Primer instante"))
        #expect(!comercios.contains("Ya es diciembre"))

        // Sin categoría: solo las que no la tienen.
        let sinCategoria = try ids(e.contexto, Consultas.entre(desde, hasta, categoria: nil))
        let esperadasSin = Set(todas.filter { $0.categoriaID == nil && $0.fecha >= desde && $0.fecha < hasta }.map(\.id))
        #expect(sinCategoria == esperadasSin)
        #expect(!sinCategoria.isEmpty)

        // Una categoría sin transacciones no devuelve nada.
        #expect(try ids(e.contexto, Consultas.entre(desde, hasta, categoria: UUID())).isEmpty)
    }

    // MARK: Pagos de Emy

    @Test("Los apartados de Emy: lo de cada intervalo está en lo que se pide")
    func apartadosDeEmy() throws {
        let e = try montar()
        let todas = try e.todas()
        let supermercado = e.categoria("Supermercado")
        let apartados = [
            ApartadoEnlace(
                titulo: "Octubre", categoriaID: supermercado, comercio: nil,
                desde: octubre.inicio(), hasta: octubre.siguiente.inicio()),
            ApartadoEnlace(
                titulo: "Noviembre", categoriaID: supermercado, comercio: nil,
                desde: noviembre.inicio(), hasta: noviembre.siguiente.inicio())
        ]
        let desde = try #require(apartados.map(\.desde).min())
        let hasta = try #require(apartados.map(\.hasta).max())
        let pedidas = try ids(e.contexto, Consultas.entre(desde, hasta))

        for apartado in apartados {
            let deEsteApartado = Set(todas.filter { $0.fecha >= apartado.desde && $0.fecha < apartado.hasta }.map(\.id))
            #expect(!deEsteApartado.isEmpty)
            #expect(deEsteApartado.isSubset(of: pedidas))
        }
        // Y no se pide lo de fuera (diciembre).
        #expect(pedidas.count < todas.count)
        #expect(pedidas == Set(todas.filter { $0.fecha >= desde && $0.fecha < hasta }.map(\.id)))
    }

    // MARK: Cuenta compartida

    @Test("Cuenta compartida: con sus transacciones salen el mismo saldo, resumen y cuenta del mes que con todas")
    func cuentaCompartida() throws {
        let e = try montar()
        let todas = try e.todas()
        let suyas = try e.contexto
            .fetch(FetchDescriptor<MovimientoGuardado>(predicate: Consultas.deLaCuenta(e.conjunta.id)))
            .map(\.nucleo)
        #expect(!suyas.isEmpty)
        #expect(suyas.count < todas.count)

        for mes in [octubre, noviembre, diciembre] {
            let conTodas = CalculosCuentaCompartida(
                cuenta: e.conjunta, mes: mes, movimientos: todas, categorias: e.categorias, hoy: hoy)
            let conLasSuyas = CalculosCuentaCompartida(
                cuenta: e.conjunta, mes: mes, movimientos: suyas, categorias: e.categorias, hoy: hoy)
            #expect(conLasSuyas.resumen == conTodas.resumen)
            #expect(conLasSuyas.saldo == conTodas.saldo)
            #expect(conLasSuyas.enElMes == conTodas.enElMes)
        }

        let delMes = CalculosCuentaCompartida(
            cuenta: e.conjunta, mes: noviembre, movimientos: suyas, categorias: e.categorias, hoy: hoy)
        #expect(delMes.resumen.aportacionPropia == Decimal(600))
        #expect(delMes.resumen.aportacionPareja == Decimal(400))
        #expect(!delMes.resumen.gastos.isEmpty)
        #expect(delMes.enElMes == 4)
        // 600 + 400 - 80 - 200 - 15
        #expect(delMes.saldo == Decimal(705))
    }

    @Test("La memoria de la cuenta compartida se repite si cambia el mes o se añade una transacción")
    func memoriaDeLaCuentaCompartida() throws {
        let e = try montar()
        let memoria = Memoria<CalculosCuentaCompartida>()
        func calcular(_ mes: Mes) throws -> CalculosCuentaCompartida {
            let suyas = try e.contexto
                .fetch(FetchDescriptor<MovimientoGuardado>(predicate: Consultas.deLaCuenta(e.conjunta.id)))
            let cuenta = try #require(try e.contexto.fetch(FetchDescriptor<CuentaGuardada>()).first { $0.id == e.conjunta.id })
            let categorias = try e.contexto.fetch(FetchDescriptor<CategoriaGuardada>())
            return CalculosCuentaCompartida.de(
                cuenta: cuenta, mes: mes, movimientos: suyas, categorias: categorias, hoy: hoy, memoria: memoria)
        }

        let primera = try calcular(noviembre)
        #expect(try calcular(noviembre).resumen == primera.resumen)
        #expect(try calcular(octubre).resumen.mes == octubre)
        #expect(try calcular(noviembre).resumen.mes == noviembre)

        e.contexto.insert(MovimientoGuardado(Movimiento(
            fecha: fecha(11, 20), importe: 100, comercio: "Otra aportación", cuentaID: e.conjunta.id, aportante: .pareja)))
        try e.contexto.save()
        let despues = try calcular(noviembre)
        #expect(despues.resumen.aportacionPareja == Decimal(500))
        #expect(despues.saldo == primera.saldo + Decimal(100))
        #expect(despues.enElMes == primera.enElMes + 1)
    }

    // MARK: Cartera

    @Test("Cartera: el efectivo con las transacciones de la cuenta es el mismo que con todas")
    func efectivoDeLaCartera() throws {
        let e = try montar()
        let todas = try e.todas()
        let suyas = try e.contexto
            .fetch(FetchDescriptor<MovimientoGuardado>(predicate: Consultas.deLaCuenta(e.inversion.id)))
            .map(\.nucleo)
        #expect(!suyas.isEmpty)
        #expect(suyas.count < todas.count)
        let datos = DatosCartera(
            activos: try e.contexto.fetch(FetchDescriptor<ActivoGuardado>()).map(\.nucleo),
            operaciones: try e.contexto.fetch(FetchDescriptor<OperacionGuardada>()).map(\.nucleo),
            precios: [])

        let conTodas = EfectivoDeInversion.calcular(cuenta: e.inversion, movimientos: todas, datos: datos, hoy: hoy)
        let conLasSuyas = EfectivoDeInversion.calcular(cuenta: e.inversion, movimientos: suyas, datos: datos, hoy: hoy)
        #expect(conLasSuyas == conTodas)
        // 1000 de saldo inicial - 100 de comisión - 200 de la compra.
        #expect(conLasSuyas == Decimal(700))
    }

    @Test("La memoria del efectivo se repite si llega una operación y no si todo sigue igual")
    func memoriaDelEfectivo() throws {
        let e = try montar()
        let memoria = Memoria<Decimal?>()
        func efectivo() throws -> Decimal? {
            let cuenta = try #require(try e.contexto.fetch(FetchDescriptor<CuentaGuardada>()).first { $0.id == e.inversion.id })
            let datos = DatosCartera(
                activos: try e.contexto.fetch(FetchDescriptor<ActivoGuardado>()).map(\.nucleo),
                operaciones: try e.contexto.fetch(FetchDescriptor<OperacionGuardada>()).map(\.nucleo),
                precios: [])
            return EfectivoDeInversion.de(
                cuenta: cuenta, movimientos: try e.guardadas(), datos: datos, hoy: hoy, memoria: memoria)
        }
        #expect(try efectivo() == Decimal(700))
        #expect(try efectivo() == Decimal(700))

        e.contexto.insert(OperacionGuardada(Operacion(
            activoID: e.activo.id, fecha: fecha(11, 20), tipo: .compra, cantidad: 1, precio: 50)))
        try e.contexto.save()
        #expect(try efectivo() == Decimal(650))
        // Sin cuenta (toda la cartera) no hay efectivo que enseñar.
        #expect(EfectivoDeInversion.de(
            cuenta: nil, movimientos: [], datos: DatosCartera(), hoy: hoy, memoria: Memoria<Decimal?>()) == nil)
    }

    // MARK: Tickets

    @Test("Ticket: el pago que casa es el mismo con los pagos de los días de al lado que con todos")
    func pagoDelTicket() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let cuenta = UUID()
        let dia = fecha(11, 10, hora: 0)
        let pagos: [Movimiento] = [
            Movimiento(fecha: fecha(11, 9, hora: 23), importe: Decimal(string: "-23.50") ?? 0, comercio: "Bar Central", cuentaID: cuenta),
            Movimiento(fecha: fecha(11, 10, hora: 14), importe: Decimal(string: "-23.50") ?? 0, comercio: "Bar Central", cuentaID: cuenta),
            Movimiento(fecha: fecha(11, 11, hora: 1), importe: Decimal(string: "-23.50") ?? 0, comercio: "Otro sitio", cuentaID: cuenta),
            Movimiento(fecha: fecha(11, 15, hora: 12), importe: Decimal(string: "-23.50") ?? 0, comercio: "Bar Central", cuentaID: cuenta),
            Movimiento(fecha: fecha(11, 10, hora: 14), importe: -5, comercio: "Bar Central", cuentaID: cuenta),
            // Un traspaso del mismo importe no es un pago.
            Movimiento(fecha: fecha(11, 10, hora: 15), importe: Decimal(string: "-23.50") ?? 0, comercio: "Traspaso", cuentaID: cuenta, transferenciaPar: UUID())
        ]
        for pago in pagos { contexto.insert(MovimientoGuardado(pago)) }
        try contexto.save()
        let todas = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(todas.count == pagos.count)

        var casados = 0
        var sinPareja = 0
        for desplazamiento in [-2, -1, 0, 1, 2, 3, 4, 5, 6] {
            let diaDelTicket = Calendar.madrid.date(byAdding: .day, value: desplazamiento, to: dia) ?? dia
            for comercio in ["Bar Central", "Otro sitio"] {
                let ticket = Ticket(
                    comercio: comercio, fecha: diaDelTicket.addingTimeInterval(10 * 3600),
                    total: Decimal(string: "23.50") ?? 0, lineas: [])
                let cercanos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>(
                    predicate: Consultas.alrededorDe(diaDelTicket, dias: 2)))
                #expect(cercanos.count < todas.count)

                let conTodos = TicketsGuardados.emparejado(ticket, movimientos: todas, tickets: [])
                let conLosCercanos = TicketsGuardados.emparejado(ticket, movimientos: cercanos, tickets: [])
                #expect(conLosCercanos?.id == conTodos?.id)
                if conTodos == nil { sinPareja += 1 } else { casados += 1 }
            }
        }
        #expect(casados > 0)
        #expect(sinPareja > 0)
    }

    @Test("La ventana de días en torno a una fecha va de medianoche a medianoche")
    func ventanaDeDias() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let dia = fecha(11, 10, hora: 15)
        let dentro = [fecha(11, 8, hora: 0), fecha(11, 10, hora: 9), fecha(11, 12, hora: 23)]
        let fuera = [fecha(11, 7, hora: 23), fecha(11, 13, hora: 0)]
        for instante in dentro + fuera {
            contexto.insert(MovimientoGuardado(Movimiento(fecha: instante, importe: -1)))
        }
        try contexto.save()
        let leidas = try contexto.fetch(FetchDescriptor<MovimientoGuardado>(
            predicate: Consultas.alrededorDe(dia, dias: 2))).map(\.fecha)
        #expect(Set(leidas) == Set(dentro))
    }

    // MARK: Aportaciones

    @Test("Una aportación no se confunde con lo de otra cuenta, aunque el importe y el día coincidan")
    func aportacionConOtraCuentaDeFondo() throws {
        let nomina = Cuenta(nombre: "Nómina", fechaSaldoInicial: fecha(11, 1))
        let conjunta = Cuenta(nombre: "Compartida", fechaSaldoInicial: fecha(11, 1), compartida: true)
        let ahorro = Cuenta(nombre: "Ahorro", fechaSaldoInicial: fecha(11, 1))
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        for (orden, cuenta) in [nomina, conjunta, ahorro].enumerated() {
            contexto.insert(CuentaGuardada(cuenta, orden: orden))
        }
        // Una línea del banco de otra cuenta con el mismo importe y el mismo día que la salida.
        contexto.insert(MovimientoGuardado(Conciliador.movimiento(
            desde: LineaExtracto(fecha: fecha(11, 2), importe: -600, concepto: "TRANSFERENCIA A OTRA PERSONA"),
            cuentaID: ahorro.id)))
        try contexto.save()

        try Aportaciones.registrar(
            importe: 600, fecha: fecha(11, 2, hora: 9), aportante: .yo, compartida: conjunta,
            origenID: nomina.id, categoriaID: nil, en: contexto)

        let guardados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        // La del ahorro se queda como estaba y se crean la salida y la entrada.
        #expect(guardados.count == 3)
        let delAhorro = try #require(guardados.first { $0.cuentaID == ahorro.id })
        #expect(delAhorro.origenCategoria != .usuario)
        #expect(guardados.contains { $0.cuentaID == nomina.id && $0.importe == -600 })
        #expect(guardados.contains { $0.cuentaID == conjunta.id && $0.importe == 600 && $0.aportante == .yo })
    }
}
