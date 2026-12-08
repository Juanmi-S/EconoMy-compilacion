import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 6.6: lo leído de un ticket se corrige antes de guardar, el repetido se reconoce y un
/// ticket guardado se borra sin llevarse su transacción.
@MainActor
@Suite("Tickets: corregir, guardar y borrar")
struct TicketsGuardadosTests {
    private let contenedor = Almacen.crearContenedor(enMemoria: true)
    private let banco = Cuenta(nombre: "Banco Azul", fechaSaldoInicial: TicketsGuardadosTests.dia(1))
    private let categorias = Categoria.iniciales()

    nonisolated private static func dia(_ numero: Int, hora: Int = 12) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: numero, hour: hora)) ?? .now
    }

    /// Un ticket en el que el lector tomó «TOTAL ENTREGADO 20,00» por el total: era 12,50.
    private var malLeido: TicketLeido {
        let ticket = Ticket(
            comercio: "SUPER LA PLAZA", fecha: Self.dia(5, hora: 13), total: 20,
            lineas: [
                LineaTicket(descripcion: "PAN", importe: Decimal(120) / 100),
                LineaTicket(descripcion: "ACEITE", importe: Decimal(1130) / 100),
            ])
        return TicketLeido(ticket: ticket, texto: "SUPER LA PLAZA\nTOTAL ENTREGADO 20,00", archivo: Data([1, 2, 3]),
                           tipoArchivo: "jpg", metodo: .basico)
    }

    /// El pago con Apple Pay de esa compra, todavía sin comercio limpio ni categoría.
    private var pago: Movimiento {
        Movimiento(
            id: Self.idPago, fecha: Self.dia(5, hora: 13), importe: Decimal(-1250) / 100, conceptoOriginal: "SUPER LA PLAZA 0042",
            origen: .applePay, estado: .porRevisar, cuentaID: banco.id)
    }

    private static let idPago = UUID()

    private func baseDeDatos(conPago: Bool) throws -> ModelContext {
        let contexto = ModelContext(contenedor)
        contexto.insert(CuentaGuardada(banco))
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        if conPago { contexto.insert(MovimientoGuardado(pago)) }
        try contexto.save()
        return contexto
    }

    private func movimientos(_ contexto: ModelContext) throws -> [MovimientoGuardado] {
        try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
    }

    private func tickets(_ contexto: ModelContext) throws -> [TicketGuardado] {
        try contexto.fetch(FetchDescriptor<TicketGuardado>())
    }

    @Test("Corregir el total y guardar: el ticket se adjunta al pago que ahora sí coincide")
    func corregirElTotal() throws {
        let contexto = try baseDeDatos(conPago: true)
        let leido = malLeido

        // Tal como se leyó, no coincide con ningún pago: se crearía un gasto de 20 €.
        #expect(TicketsGuardados.emparejado(
            leido.ticket, movimientos: try movimientos(contexto), tickets: try tickets(contexto)) == nil)

        // El usuario escribe el total bueno y arregla el nombre.
        let corregido = try #require(VistaImportarTicket.corregido(
            leido.ticket, comercio: "Super La Plaza", fecha: Self.dia(5, hora: 13), textoTotal: "12,50"))
        #expect(corregido.total == Decimal(1250) / 100)
        #expect(TicketsGuardados.emparejado(
            corregido, movimientos: try movimientos(contexto), tickets: try tickets(contexto))?.id == Self.idPago)

        let adjuntoA = TicketsGuardados.guardar(corregido, leido: leido, cuentaID: banco.id, en: contexto)
        #expect(adjuntoA == Self.idPago)

        let lectura = ModelContext(contenedor)
        let guardados = try movimientos(lectura)
        #expect(guardados.count == 1)
        let elPago = try #require(guardados.first)
        #expect(elPago.importe == Decimal(-1250) / 100)
        #expect(elPago.comercio == "Super La Plaza")
        #expect(elPago.origen == .applePay)
        let ticket = try #require(try tickets(lectura).first)
        #expect(ticket.total == Decimal(1250) / 100)
        #expect(ticket.comercio == "Super La Plaza")
        #expect(ticket.movimientoID == Self.idPago)
        #expect(ticket.ticket?.lineas.count == 2)
        #expect(ticket.archivo == Data([1, 2, 3]))
        #expect(ticket.textoOriginal.contains("TOTAL ENTREGADO"))
    }

    @Test("Sin un pago que coincida, se crea el gasto con lo corregido, no con lo leído")
    func creaElGasto() throws {
        let contexto = try baseDeDatos(conPago: false)
        let leido = malLeido
        let corregido = try #require(VistaImportarTicket.corregido(
            leido.ticket, comercio: "Super La Plaza", fecha: Self.dia(4, hora: 13), textoTotal: "12,5"))

        let creado = try #require(TicketsGuardados.guardar(corregido, leido: leido, cuentaID: banco.id, en: contexto))
        let gasto = try #require(try movimientos(contexto).first)
        #expect(gasto.id == creado)
        #expect(gasto.importe == Decimal(-1250) / 100)
        #expect(gasto.comercio == "Super La Plaza")
        #expect(gasto.origen == .ticket)
        #expect(gasto.cuentaID == banco.id)
        #expect(Calendar.madrid.isDate(gasto.fecha, inSameDayAs: Self.dia(4)))
        #expect(try tickets(contexto).first?.movimientoID == creado)
    }

    @Test("Un total en blanco, a cero o que no es un número no se puede guardar")
    func totalQueNoVale() {
        let ticket = malLeido.ticket
        for texto in ["", "0", "0,00", "doce", "-"] {
            #expect(VistaImportarTicket.corregido(ticket, comercio: "Super", fecha: Self.dia(5), textoTotal: texto) == nil)
        }
        #expect(VistaImportarTicket.corregido(ticket, comercio: "Super", fecha: Self.dia(5), textoTotal: "7")?.total == 7)
        // Un comercio en blanco deja el que se leyó.
        #expect(VistaImportarTicket.corregido(ticket, comercio: " ", fecha: Self.dia(5), textoTotal: "7")?.comercio == "SUPER LA PLAZA")
    }

    @Test("El ticket repetido se reconoce antes de guardarlo otra vez")
    func repetido() throws {
        let contexto = try baseDeDatos(conPago: true)
        let leido = malLeido
        let corregido = try #require(VistaImportarTicket.corregido(
            leido.ticket, comercio: "Super La Plaza", fecha: Self.dia(5, hora: 13), textoTotal: "12,50"))
        #expect(!TicketsGuardados.yaImportado(corregido, en: try tickets(contexto)))
        TicketsGuardados.guardar(corregido, leido: leido, cuentaID: banco.id, en: contexto)

        // El mismo, leído otra vez: con otra hora y otras mayúsculas sigue siendo el mismo.
        let otraVez = try #require(VistaImportarTicket.corregido(
            leido.ticket, comercio: "SUPER LA PLAZA", fecha: Self.dia(5, hora: 20), textoTotal: "12,50"))
        #expect(TicketsGuardados.yaImportado(otraVez, en: try tickets(contexto)))
        // Sin corregir (20 €), o de otro día, no lo es.
        #expect(!TicketsGuardados.yaImportado(leido.ticket, en: try tickets(contexto)))
        let otroDia = try #require(VistaImportarTicket.corregido(
            leido.ticket, comercio: "Super La Plaza", fecha: Self.dia(6), textoTotal: "12,50"))
        #expect(!TicketsGuardados.yaImportado(otroDia, en: try tickets(contexto)))

        // Si aun así se guarda, el pago ya tiene ticket: el segundo crea su propio gasto.
        let segundo = try #require(TicketsGuardados.guardar(otraVez, leido: leido, cuentaID: banco.id, en: contexto))
        #expect(segundo != Self.idPago)
        #expect(try tickets(contexto).count == 2)
    }

    @Test("Borrar un ticket deja la transacción, y el que ya no está no se puede borrar")
    func borrar() throws {
        let contexto = try baseDeDatos(conPago: true)
        let leido = malLeido
        let corregido = try #require(VistaImportarTicket.corregido(
            leido.ticket, comercio: "Super La Plaza", fecha: Self.dia(5, hora: 13), textoTotal: "12,50"))
        TicketsGuardados.guardar(corregido, leido: leido, cuentaID: banco.id, en: contexto)
        let id = try #require(try tickets(contexto).first?.id)

        #expect(TicketsGuardados.borrar(id, en: contexto) == nil)

        let lectura = ModelContext(contenedor)
        #expect(try tickets(lectura).isEmpty)
        let queda = try #require(try movimientos(lectura).first)
        #expect(queda.id == Self.idPago)
        #expect(queda.comercio == "Super La Plaza")
        #expect(queda.importe == Decimal(-1250) / 100)
        #expect(TicketsGuardados.borrar(id, en: contexto) == .noExiste)

        // El gasto que creó un ticket también se queda al borrar el ticket.
        let otro = try #require(VistaImportarTicket.corregido(
            leido.ticket, comercio: "Gimnasio Centro", fecha: Self.dia(8), textoTotal: "35"))
        let creado = try #require(TicketsGuardados.guardar(otro, leido: leido, cuentaID: banco.id, en: contexto))
        let suTicket = try #require(try tickets(contexto).first?.id)
        #expect(TicketsGuardados.borrar(suTicket, en: contexto) == nil)
        #expect(try movimientos(contexto).contains { $0.id == creado })
        #expect(try tickets(contexto).isEmpty)
    }

    @Test("Un supermercado conocido va a Supermercado, por palabras enteras; una regla tuya manda")
    func categoriaDelGasto() throws {
        let contexto = try baseDeDatos(conPago: false)
        let guardadas = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())
        let supermercado = try #require(guardadas.first { $0.nombre == "Supermercado" })
        let otra = try #require(guardadas.first { !$0.esIngreso && $0.id != supermercado.id })

        #expect(TicketsGuardados.categoria(para: "DIA Market", reglas: [], categorias: guardadas)?.0 == supermercado.id)
        #expect(TicketsGuardados.categoria(para: "Lidl-Centro", reglas: [], categorias: guardadas)?.0 == supermercado.id)
        // «dia» dentro de otra palabra no es el supermercado.
        #expect(TicketsGuardados.categoria(para: "Media Tienda", reglas: [], categorias: guardadas) == nil)
        #expect(TicketsGuardados.categoria(para: "Diario del Sur", reglas: [], categorias: guardadas) == nil)
        #expect(TicketsGuardados.categoria(para: "Super La Plaza", reglas: [], categorias: guardadas) == nil)

        let regla = Regla.nueva(para: "Super La Plaza", categoriaID: otra.id)
        #expect(TicketsGuardados.categoria(para: "SUPER LA PLAZA", reglas: [regla], categorias: guardadas)?.0 == otra.id)
    }

    @Test("Las fotos del carrete tienen los mismos topes que el resto de entradas")
    func fotosDelCarrete() throws {
        let foto = Data(repeating: 7, count: 100)
        guard case .imagenes(let fotos) = try FuenteTicket.deFotos([foto, foto]) else {
            Issue.record("Las fotos tienen que llegar como imágenes")
            return
        }
        #expect(fotos.count == 2)
        #expect(throws: ErrorTicket.ilegible) { try FuenteTicket.deFotos([]) }
        #expect(throws: ErrorTicket.demasiadoGrande) { try FuenteTicket.deFotos([foto], tamanoMaximo: 99) }
        #expect(throws: ErrorTicket.demasiadasImagenes) {
            try FuenteTicket.deFotos(Array(repeating: foto, count: ImportadorDeTickets.maximoDeImagenes + 1))
        }
    }

    @Test("La explicación dice qué mirar: el total que falta, los productos que no suman, la fecha que no venía")
    func explicacion() {
        let ticket = malLeido.ticket
        #expect(VistaImportarTicket.explicacion(.basico, ticket: ticket, sinFechaLeida: false, totalValido: false)
            == "Escribe el total del ticket para poder guardarlo.")
        #expect(VistaImportarTicket.explicacion(.lectorPropio, ticket: ticket, sinFechaLeida: false, totalValido: true)
            == "Los productos no suman el total. Revísalo.")
        #expect(VistaImportarTicket.explicacion(.inteligencia, ticket: ticket, sinFechaLeida: true, totalValido: true)
            .hasSuffix("El ticket no traía fecha: se ha puesto la de hoy."))
    }
}
