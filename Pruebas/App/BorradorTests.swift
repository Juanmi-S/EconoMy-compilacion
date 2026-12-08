import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 4.3: la app borra con la regla única del núcleo. Tras cada borrado, el almacén queda
/// igual que dice la regla y no hay nada apuntando a algo que ya no existe.
@MainActor
@Suite("Borrados en el almacén")
struct BorradorTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now

    private func almacen() throws -> ModelContext {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        DatosDemo.cargar(en: contexto, hoy: hoy)
        try contexto.save()
        return contexto
    }

    private func porID<Dato: Identifiable>(_ datos: [Dato]) -> [Dato] where Dato.ID == UUID {
        datos.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    /// Borra en el almacén y comprueba que queda como dice la regla del núcleo.
    @discardableResult
    private func borrar(
        _ borrable: Borrable, en contexto: ModelContext, sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> EfectoDeBorrado {
        let antes = try Copias.crear(contexto: contexto)
        let efecto = Borrados.efecto(de: borrable, en: antes)
        let esperado = Borrados.aplicar(efecto, a: antes)

        let impedimento = Borrador.borrar(borrable, en: contexto)
        #expect(impedimento == efecto.impedimento, sourceLocation: sourceLocation)
        #expect(!contexto.hasChanges, sourceLocation: sourceLocation)

        // Se lee con otro contexto: lo que cuenta es lo que ha quedado guardado.
        let despues = try Copias.crear(contexto: ModelContext(contexto.container))
        #expect(porID(despues.cuentas) == porID(esperado.cuentas), sourceLocation: sourceLocation)
        #expect(porID(despues.categorias) == porID(esperado.categorias), sourceLocation: sourceLocation)
        #expect(porID(despues.movimientos) == porID(esperado.movimientos), sourceLocation: sourceLocation)
        #expect(porID(despues.reglas) == porID(esperado.reglas), sourceLocation: sourceLocation)
        #expect(Set(despues.tickets.map(\.id)) == Set(esperado.tickets.map(\.id)), sourceLocation: sourceLocation)
        #expect(porID(despues.presupuestos) == porID(esperado.presupuestos), sourceLocation: sourceLocation)
        #expect(porID(despues.activos) == porID(esperado.activos), sourceLocation: sourceLocation)
        #expect(porID(despues.operaciones) == porID(esperado.operaciones), sourceLocation: sourceLocation)
        #expect(Set(despues.precios) == Set(esperado.precios), sourceLocation: sourceLocation)
        #expect(porID(despues.planes) == porID(esperado.planes), sourceLocation: sourceLocation)
        #expect(porID(despues.metas) == porID(esperado.metas), sourceLocation: sourceLocation)

        let nuevos = Borrados.huerfanos(en: despues).subtracting(Borrados.huerfanos(en: antes))
        #expect(nuevos.isEmpty, "Ha quedado algo huérfano", sourceLocation: sourceLocation)
        return efecto
    }

    @Test("Los datos de ejemplo no tienen nada huérfano")
    func partida() throws {
        let datos = try Copias.crear(contexto: try almacen())
        #expect(Borrados.huerfanos(en: datos).isEmpty)
    }

    @Test("Con la transacción se va su ticket")
    func transaccionConTicket() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let conTicket = try #require(datos.tickets.compactMap(\.movimientoID).first)
        let efecto = try borrar(.movimiento(conTicket), en: contexto)
        #expect(efecto.movimientos == [conTicket])
        #expect(efecto.tickets.count == 1)
        #expect(try contexto.fetchCount(FetchDescriptor<TicketGuardado>()) == datos.tickets.count - 1)
    }

    @Test("Al borrar una pata de un traspaso, la otra vuelve a contar")
    func pataDeUnTraspaso() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let pata = try #require(datos.movimientos.first { $0.transferenciaPar != nil })
        let pareja = try #require(pata.transferenciaPar)
        let efecto = try borrar(.movimiento(pata.id), en: contexto)
        #expect(efecto.dejanDeSerTraspaso == [pareja])
        let guardada = try #require(try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).first { $0.id == pareja })
        #expect(guardada.transferenciaPar == nil)
    }

    @Test("Borrar una pata para deshacer deja la otra como transacción normal, y la encuentra por su identificador")
    func pataParaDeshacer() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let pata = try #require(datos.movimientos.first { $0.transferenciaPar != nil })
        let pareja = try #require(pata.transferenciaPar)

        let borrada = try #require(Borrador.borrarParaDeshacer(pata.id, en: contexto))
        #expect(borrada.pareja == pareja)
        let guardada = try #require(try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).first { $0.id == pareja })
        #expect(guardada.transferenciaPar == nil)
        #expect(!guardada.traspasoManual)
        #expect(try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).allSatisfy { $0.id != pata.id })
    }

    @Test("Con la cuenta se van sus transacciones y sus tickets; los traspasos y las metas se sueltan")
    func cuenta() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let conActivos = Set(datos.activos.compactMap(\.cuentaID))
        for cuenta in datos.cuentas where !conActivos.contains(cuenta.id) {
            let efecto = try borrar(.cuenta(cuenta.id), en: contexto)
            #expect(efecto.sePuede)
        }
        // Queda solo la de inversión, con todo lo suyo.
        #expect(try contexto.fetchCount(FetchDescriptor<CuentaGuardada>()) == conActivos.count)
        #expect(try contexto.fetchCount(FetchDescriptor<ActivoGuardado>()) == datos.activos.count)
    }

    @Test("Una cuenta de inversión con activos no se puede eliminar, y no cambia nada")
    func cuentaConActivos() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let inversion = try #require(datos.activos.compactMap(\.cuentaID).first)
        let efecto = try borrar(.cuenta(inversion), en: contexto)
        #expect(efecto.impedimento == .cuentaConActivos(datos.activos.count))
        #expect(Borrador.texto(.cuentaConActivos(3))
            == "Esta cuenta guarda 3 activos. Bórralos o pásalos a otra cuenta antes de borrarla.")
    }

    @Test("Una categoría con transacciones pide a cuál pasan, y con destino se llevan allí con sus reglas")
    func categoria() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let supermercado = try #require(datos.categorias.first { $0.nombre == "Supermercado" })
        let compras = try #require(datos.categorias.first { $0.nombre == "Compras" })
        let suyas = datos.movimientos.filter { $0.categoriaID == supermercado.id }.count
        #expect(suyas > 0)

        let sinDestino = try borrar(.categoria(supermercado.id, pasarA: nil), en: contexto)
        #expect(sinDestino.impedimento == .categoriaConTransacciones(suyas))

        let conDestino = try borrar(.categoria(supermercado.id, pasarA: compras.id), en: contexto)
        #expect(conDestino.sePuede)
        #expect(conDestino.movimientosRecategorizados.count == suyas)
        let movimientos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(!movimientos.contains { $0.categoriaID == supermercado.id })
        let reglas = try contexto.fetch(FetchDescriptor<ReglaGuardada>())
        #expect(reglas.contains { $0.patron == "Mercadona" && $0.categoriaID == compras.id })
        let presupuestos = try contexto.fetch(FetchDescriptor<PresupuestoGuardado>())
        #expect(!presupuestos.contains { $0.categoriaID == supermercado.id })
    }

    @Test("Con el activo se van sus operaciones, sus precios y su plan")
    func activo() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        for activo in datos.activos {
            let efecto = try borrar(.activo(activo.id), en: contexto)
            #expect(efecto.sePuede)
        }
        #expect(try contexto.fetchCount(FetchDescriptor<OperacionGuardada>()) == 0)
        #expect(try contexto.fetchCount(FetchDescriptor<PrecioGuardado>()) == 0)
        #expect(try contexto.fetchCount(FetchDescriptor<PlanGuardado>()) == 0)
        // Sin activos, la cuenta de inversión ya se puede eliminar.
        let inversion = try #require(datos.activos.compactMap(\.cuentaID).first)
        #expect(try borrar(.cuenta(inversion), en: contexto).sePuede)
    }

    @Test("Con el plan se van sus compras por confirmar; las confirmadas se quedan sin plan")
    func plan() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let plan = try #require(datos.planes.first)
        let efecto = try borrar(.plan(plan.id), en: contexto)
        #expect(!efecto.operaciones.isEmpty)
        #expect(!efecto.operacionesSinPlan.isEmpty)
        let operaciones = try contexto.fetch(FetchDescriptor<OperacionGuardada>())
        #expect(!operaciones.contains { $0.planID == plan.id })
    }

    @Test("Varias transacciones a la vez, con sus tickets")
    func variasTransacciones() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let conTicket = Set(datos.tickets.compactMap(\.movimientoID))
        #expect(conTicket.count > 1)
        Borrador.borrar(movimientos: conTicket, en: contexto)
        #expect(try contexto.fetchCount(FetchDescriptor<TicketGuardado>()) == 0)
        #expect(try contexto.fetchCount(FetchDescriptor<MovimientoGuardado>()) == datos.movimientos.count - conTicket.count)
        #expect(Borrados.huerfanos(en: try Copias.crear(contexto: contexto)).isEmpty)
    }

    @Test("Deshacer un borrado devuelve la transacción con su ticket")
    func deshacerConTicket() throws {
        let contexto = try almacen()
        let antes = try Copias.crear(contexto: contexto)
        let conTicket = try #require(antes.tickets.compactMap(\.movimientoID).first)

        let borrada = try #require(Borrador.borrarParaDeshacer(conTicket, en: contexto))
        #expect(borrada.tickets.count == 1)
        #expect(try contexto.fetchCount(FetchDescriptor<TicketGuardado>()) == antes.tickets.count - 1)

        Borrador.deshacer(borrada, en: contexto)
        let despues = try Copias.crear(contexto: ModelContext(contexto.container))
        #expect(porID(despues.movimientos) == porID(antes.movimientos))
        // El ticket vuelve entero: con sus productos y su fecha de alta.
        #expect(despues.tickets.sorted { $0.id.uuidString < $1.id.uuidString }
            == antes.tickets.sorted { $0.id.uuidString < $1.id.uuidString })
    }

    @Test("Deshacer el borrado de una pata de un traspaso lo vuelve a enlazar")
    func deshacerTraspaso() throws {
        let contexto = try almacen()
        let antes = try Copias.crear(contexto: contexto)
        let pata = try #require(antes.movimientos.first { $0.transferenciaPar != nil })

        let borrada = try #require(Borrador.borrarParaDeshacer(pata.id, en: contexto))
        #expect(borrada.pareja == pata.transferenciaPar)
        Borrador.deshacer(borrada, en: contexto)

        let despues = try Copias.crear(contexto: ModelContext(contexto.container))
        #expect(porID(despues.movimientos) == porID(antes.movimientos))
        #expect(Borrados.huerfanos(en: despues).isEmpty)
        #expect(Borrador.borrarParaDeshacer(UUID(), en: contexto) == nil)
    }

    @Test("El motivo de no poder borrar se dice con sus números")
    func textos() {
        #expect(Borrador.texto(.cuentaConActivos(1))
            == "Esta cuenta guarda un activo. Bórralo o pásalo a otra cuenta antes de borrarla.")
        #expect(Borrador.texto(.categoriaConTransacciones(12))
            == "Esta categoría tiene 12 transacciones. Elige a qué categoría pasan antes de borrarla.")
        #expect(HojaPasarTransacciones.explicacion(nombre: "Supermercado", transacciones: 1)
            == "«Supermercado» tiene una transacción, que pasará a la categoría que elijas, junto con sus reglas. "
            + "Si tenía un presupuesto, se borra.")
        #expect(HojaPasarTransacciones.explicacion(nombre: "Supermercado", transacciones: 24).hasPrefix(
            "«Supermercado» tiene 24 transacciones, que pasarán a la categoría que elijas"))
    }

    @Test("Lo que ya no existe no se borra dos veces")
    func noExiste() throws {
        let contexto = try almacen()
        #expect(Borrador.borrar(.movimiento(UUID()), en: contexto) == .noExiste)
        #expect(Borrador.borrar(.cuenta(UUID()), en: contexto) == .noExiste)
    }
}
