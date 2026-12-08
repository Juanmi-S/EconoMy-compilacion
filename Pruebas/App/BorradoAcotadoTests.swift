import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Borrar transacciones pide a la base de datos solo lo que el núcleo necesita, y el resultado
/// es el mismo que con todos los datos.
@MainActor
@Suite("Borrado acotado de transacciones")
struct BorradoAcotadoTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now

    /// Lo que usan las pruebas, con sus identificadores.
    private struct Escenario {
        let contexto: ModelContext
        let cuenta: Cuenta
        let suelta: UUID
        let conTicket: UUID
        let patas: (UUID, UUID)
        let importada: UUID
        let lote: UUID
        let ajenas: Set<UUID>
    }

    private func dia(_ numero: Int) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: numero, hour: 12)) ?? hoy
    }

    /// Unas decenas de transacciones ajenas, dos traspasos ajenos, tickets ajenos y, aparte, las
    /// que se borran: una suelta, una con ticket, las dos patas de un traspaso (una con ticket) y
    /// una importada con su lote.
    private func escenario() throws -> Escenario {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let cuenta = Cuenta(nombre: "Nómina", fechaSaldoInicial: dia(1))
        let ahorro = Cuenta(nombre: "Ahorro", fechaSaldoInicial: dia(1))
        contexto.insert(CuentaGuardada(cuenta, orden: 0))
        contexto.insert(CuentaGuardada(ahorro, orden: 1))

        var ajenas: Set<UUID> = []
        for numero in 1...40 {
            let movimiento = Movimiento(
                fecha: dia(1 + numero % 28), importe: Decimal(-numero), comercio: "Tienda \(numero)", cuentaID: cuenta.id)
            ajenas.insert(movimiento.id)
            contexto.insert(MovimientoGuardado(movimiento))
            if numero % 8 == 0 {
                let ticket = Ticket(comercio: "Tienda \(numero)", fecha: dia(2), total: Decimal(numero), lineas: [])
                contexto.insert(TicketGuardado(ticket, movimientoID: movimiento.id))
            }
        }
        for numero in 1...2 {
            let ida = UUID(), vuelta = UUID()
            let salida = Movimiento(
                id: ida, fecha: dia(5), importe: Decimal(-100 * numero), comercio: "A ahorro \(numero)",
                cuentaID: cuenta.id, transferenciaPar: vuelta, traspasoManual: true)
            let entrada = Movimiento(
                id: vuelta, fecha: dia(5), importe: Decimal(100 * numero), comercio: "De nómina \(numero)",
                cuentaID: ahorro.id, transferenciaPar: ida, traspasoManual: true)
            ajenas.formUnion([ida, vuelta])
            contexto.insert(MovimientoGuardado(salida))
            contexto.insert(MovimientoGuardado(entrada))
        }

        let suelta = Movimiento(fecha: dia(10), importe: -12, comercio: "Cafetería Central", cuentaID: cuenta.id)
        let conTicket = Movimiento(fecha: dia(11), importe: -30, comercio: "Super La Plaza", cuentaID: cuenta.id)
        let ida = UUID(), vuelta = UUID()
        let pata = Movimiento(
            id: ida, fecha: dia(12), importe: -200, comercio: "A ahorro", cuentaID: cuenta.id,
            transferenciaPar: vuelta, traspasoManual: true)
        let pareja = Movimiento(
            id: vuelta, fecha: dia(12), importe: 200, comercio: "De nómina", cuentaID: ahorro.id,
            transferenciaPar: ida, traspasoManual: true)
        let lote = LoteDeImportacion(fecha: dia(13), cuentaID: cuenta.id, archivo: "extracto.csv", creadas: 1)
        let importada = Movimiento(
            fecha: dia(13), importe: -9, comercio: "Panadería Trigo", origen: .importacion, cuentaID: cuenta.id,
            lote: lote.id)
        for movimiento in [suelta, conTicket, pata, pareja, importada] {
            contexto.insert(MovimientoGuardado(movimiento))
        }
        contexto.insert(LoteGuardado(lote))
        let ticket = Ticket(comercio: "Super La Plaza", fecha: dia(11), total: 30, lineas: [])
        contexto.insert(TicketGuardado(ticket, movimientoID: conTicket.id))
        // La pata del traspaso también tiene ticket: se va con ella.
        contexto.insert(TicketGuardado(ticket, movimientoID: pata.id))
        try contexto.save()
        return Escenario(
            contexto: contexto, cuenta: cuenta, suelta: suelta.id, conTicket: conTicket.id, patas: (ida, vuelta),
            importada: importada.id, lote: lote.id, ajenas: ajenas)
    }

    private func porID(_ datos: [Movimiento]) -> [Movimiento] {
        datos.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private func tickets(_ datos: CopiaDeSeguridad) -> [TicketAdjunto] {
        datos.tickets.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    @Test("Borrar una transacción con ticket y pareja deja lo ajeno intacto, y deshacer lo devuelve todo")
    func borrarYDeshacer() throws {
        let e = try escenario()
        let antes = try Copias.crear(contexto: e.contexto)

        let borrada = try #require(Borrador.borrarParaDeshacer(e.patas.0, en: e.contexto))
        #expect(borrada.pareja == e.patas.1)
        #expect(borrada.parejaManual)
        #expect(borrada.tickets.count == 1)

        let despues = try Copias.crear(contexto: ModelContext(e.contexto.container))
        #expect(!despues.movimientos.contains { $0.id == e.patas.0 })
        #expect(despues.tickets.allSatisfy { $0.movimientoID != e.patas.0 })
        #expect(despues.tickets.count == antes.tickets.count - 1)
        let pareja = try #require(despues.movimientos.first { $0.id == e.patas.1 })
        #expect(pareja.transferenciaPar == nil)
        #expect(!pareja.traspasoManual)
        // Lo ajeno, igual que estaba.
        for id in e.ajenas {
            let antiguo = try #require(antes.movimientos.first { $0.id == id })
            let actual = despues.movimientos.first { $0.id == id }
            #expect(actual == antiguo)
        }
        #expect(despues.movimientos.count == antes.movimientos.count - 1)
        #expect(Borrados.huerfanos(en: despues).isEmpty)

        Borrador.deshacer(borrada, en: e.contexto)
        let devuelto = try Copias.crear(contexto: ModelContext(e.contexto.container))
        #expect(porID(devuelto.movimientos) == porID(antes.movimientos))
        #expect(tickets(devuelto) == tickets(antes))
    }

    @Test("Borrar con Borrador.borrar quita la transacción y sus tickets, y nada más")
    func borrarSueltaYConTicket() throws {
        let e = try escenario()
        let antes = try Copias.crear(contexto: e.contexto)

        #expect(Borrador.borrar(.movimiento(e.conTicket), en: e.contexto) == nil)
        #expect(Borrador.borrar(.movimiento(e.suelta), en: e.contexto) == nil)
        #expect(Borrador.borrar(.movimiento(e.suelta), en: e.contexto) == .noExiste)

        let despues = try Copias.crear(contexto: ModelContext(e.contexto.container))
        #expect(despues.movimientos.count == antes.movimientos.count - 2)
        #expect(despues.tickets.count == antes.tickets.count - 1)
        #expect(Set(despues.movimientos.map(\.id)).isSuperset(of: e.ajenas))
        #expect(Borrados.huerfanos(en: despues).isEmpty)
    }

    @Test("El efecto con el subconjunto es el mismo que con todos los datos")
    func efectoIgualQueConTodo() throws {
        let e = try escenario()
        let todo = Borrador.datos(e.contexto)

        for id in [e.suelta, e.conTicket, e.patas.0, e.patas.1, e.importada, UUID()] {
            let completo = Borrados.efecto(de: .movimiento(id), en: todo)
            #expect(Borrador.efecto(de: .movimiento(id), en: e.contexto) == completo)
        }

        // Una importada, con su lote: la transacción se borra igual por el camino acotado.
        let conLote = Borrados.efecto(de: .movimiento(e.importada), en: todo)
        #expect(conLote.movimientos == [e.importada])
        #expect(Borrador.efecto(de: .movimiento(e.importada), en: e.contexto) == conLote)

        // Varias a la vez.
        let varias: Set<UUID> = [e.suelta, e.conTicket, e.patas.0, e.importada, UUID()]
        let acotados = try #require(Borrador.datosDeLosMovimientos(varias, en: e.contexto))
        let completo = Borrados.efecto(deLosMovimientos: varias, en: todo)
        #expect(Borrados.efecto(deLosMovimientos: varias, en: acotados) == completo)
        #expect(completo.dejanDeSerTraspaso == [e.patas.1])
        #expect(completo.tickets.count == 2)

        // Y el subconjunto es pequeño: no trae lo ajeno.
        #expect(acotados.movimientos.count == 5)
        #expect(acotados.tickets.count == 2)
    }

    @Test("Con un traspaso cuya pareja no le corresponde, el efecto sigue siendo el mismo")
    func parejaUnidireccional() throws {
        let e = try escenario()
        // Un movimiento ajeno que apunta a la suelta sin que ella le apunte.
        let intruso = Movimiento(fecha: dia(20), importe: -1, comercio: "Suelto", transferenciaPar: e.suelta)
        e.contexto.insert(MovimientoGuardado(intruso))
        try e.contexto.save()
        let completo = Borrados.efecto(de: .movimiento(e.suelta), en: Borrador.datos(e.contexto))
        #expect(completo.dejanDeSerTraspaso == [intruso.id])
        #expect(Borrador.efecto(de: .movimiento(e.suelta), en: e.contexto) == completo)
    }

    @Test("Borrar varias a la vez deja lo mismo que con todos los datos")
    func borrarVarias() throws {
        let e = try escenario()
        let antes = try Copias.crear(contexto: e.contexto)
        let ids: Set<UUID> = [e.conTicket, e.patas.0, e.importada]
        let esperado = Borrados.aplicar(Borrados.efecto(deLosMovimientos: ids, en: antes), a: antes)

        Borrador.borrar(movimientos: ids, en: e.contexto)

        let despues = try Copias.crear(contexto: ModelContext(e.contexto.container))
        #expect(porID(despues.movimientos) == porID(esperado.movimientos))
        #expect(Set(despues.tickets.map(\.id)) == Set(esperado.tickets.map(\.id)))
        #expect(Borrados.huerfanos(en: despues).isEmpty)
    }

    @Test("Por encima del umbral se piden todas; por debajo, solo las nombradas; el resultado es el mismo")
    func umbral() throws {
        let e = try escenario()
        let umbral = Borrador.umbralDeIdentificadores
        var alLimite: Set<UUID> = [e.conTicket]
        while alLimite.count < umbral { alLimite.insert(UUID()) }
        #expect(alLimite.count == umbral)
        #expect(Borrador.datosDeLosMovimientos(alLimite, en: e.contexto) != nil)

        let demasiadas = alLimite.union([UUID()])
        #expect(demasiadas.count == umbral + 1)
        #expect(Borrador.datosDeLosMovimientos(demasiadas, en: e.contexto) == nil)

        // Con más del umbral, borrar sigue funcionando como siempre.
        let antes = try Copias.crear(contexto: e.contexto)
        Borrador.borrar(movimientos: demasiadas, en: e.contexto)
        let despues = try Copias.crear(contexto: ModelContext(e.contexto.container))
        #expect(despues.movimientos.count == antes.movimientos.count - 1)
        #expect(despues.tickets.count == antes.tickets.count - 1)
        #expect(!despues.movimientos.contains { $0.id == e.conTicket })
    }

    @Test("Borrar una categoría con más transacciones que el umbral las recoloca todas")
    func categoriaConMuchas() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let origen = EconoMyCore.Categoria(nombre: "Origen", icono: "tag", color: "azul", grupo: .necesidades)
        let destino = EconoMyCore.Categoria(nombre: "Destino", icono: "tag", color: "azul", grupo: .necesidades)
        contexto.insert(CategoriaGuardada(origen))
        contexto.insert(CategoriaGuardada(destino))
        let cantidad = Borrador.umbralDeIdentificadores + 20
        for numero in 0..<cantidad {
            contexto.insert(MovimientoGuardado(Movimiento(
                fecha: dia(1 + numero % 28), importe: -1, comercio: "Tienda", categoriaID: origen.id)))
        }
        contexto.insert(MovimientoGuardado(Movimiento(fecha: dia(3), importe: -1, comercio: "Otra", categoriaID: destino.id)))
        try contexto.save()

        let impedimento = Borrador.borrar(.categoria(origen.id, pasarA: destino.id), en: contexto)
        #expect(impedimento == nil)
        let movimientos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(movimientos.count == cantidad + 1)
        #expect(movimientos.allSatisfy { $0.categoriaID == destino.id })
    }
}
