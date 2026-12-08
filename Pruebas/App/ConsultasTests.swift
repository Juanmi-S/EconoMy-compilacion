import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 4.7: las consultas filtran en la base de datos. Cada una tiene que devolver lo mismo
/// que filtrar a mano todas las transacciones, y nada más.
@MainActor
@Suite("Consultas con filtro")
struct ConsultasTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now

    private func almacen() throws -> (contexto: ModelContext, todas: [Movimiento]) {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        DatosDemo.cargar(en: contexto, hoy: hoy)
        // Dos por revisar y un pago justo en el primer instante del mes siguiente.
        let noviembre = Mes(año: 2026, numero: 11)
        contexto.insert(MovimientoGuardado(Movimiento(
            fecha: hoy, importe: -9, comercio: "Bar Central", origen: .applePay, estado: .porRevisar)))
        contexto.insert(MovimientoGuardado(Movimiento(
            fecha: noviembre.inicio(), importe: -4, comercio: "Primer instante", estado: .porRevisar)))
        contexto.insert(MovimientoGuardado(Movimiento(
            fecha: noviembre.siguiente.inicio(), importe: -5, comercio: "Ya es diciembre")))
        try contexto.save()
        let todas = try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
        return (contexto, todas)
    }

    private func ids(_ contexto: ModelContext, _ filtro: Predicate<MovimientoGuardado>) throws -> Set<UUID> {
        Set(try contexto.fetch(FetchDescriptor<MovimientoGuardado>(predicate: filtro)).map(\.id))
    }

    @Test("La consulta de un mes devuelve solo ese mes, con sus dos bordes")
    func delMes() throws {
        let (contexto, todas) = try almacen()
        let noviembre = Mes(año: 2026, numero: 11)
        let leidas = try ids(contexto, Consultas.delMes(noviembre))
        #expect(leidas == Set(todas.filter { noviembre.contiene($0.fecha) }.map(\.id)))
        #expect(!leidas.isEmpty)
        #expect(leidas.count < todas.count)
        // El primer instante del mes entra; el primero del siguiente, no.
        let comercios = Set(todas.filter { leidas.contains($0.id) }.map(\.comercio))
        #expect(comercios.contains("Primer instante"))
        #expect(!comercios.contains("Ya es diciembre"))
    }

    @Test("Por revisar devuelve solo lo que está por revisar")
    func porRevisar() throws {
        let (contexto, todas) = try almacen()
        let leidas = try ids(contexto, Consultas.porRevisar())
        #expect(leidas == Set(todas.filter { $0.estado == .porRevisar }.map(\.id)))
        #expect(leidas.count >= 2)
        #expect(leidas.count < todas.count)
    }

    @Test("Las de una cuenta, y las de una cuenta en un mes")
    func deLaCuenta() throws {
        let (contexto, todas) = try almacen()
        let cuentas = try contexto.fetch(FetchDescriptor<CuentaGuardada>())
        let nomina = try #require(cuentas.first { $0.nombre == "Nómina" }).id
        let noviembre = Mes(año: 2026, numero: 11)

        let suyas = try ids(contexto, Consultas.deLaCuenta(nomina))
        #expect(suyas == Set(todas.filter { $0.cuentaID == nomina }.map(\.id)))
        #expect(!suyas.isEmpty)

        let delMes = try ids(contexto, Consultas.deLaCuenta(nomina, en: noviembre))
        #expect(delMes == Set(todas.filter { $0.cuentaID == nomina && noviembre.contiene($0.fecha) }.map(\.id)))
        #expect(!delMes.isEmpty)
        #expect(delMes.count < suyas.count)

        // Una cuenta que no existe (el formulario de una cuenta nueva) no tiene ninguna, ni
        // siquiera las transacciones sin cuenta.
        #expect(try ids(contexto, Consultas.deLaCuenta(UUID())).isEmpty)
    }

    @Test("El último pago con Apple Pay y «hay alguna» no cargan más que una")
    func unaSola() throws {
        let (contexto, todas) = try almacen()
        let ultimo = try contexto.fetch(Consultas.ultima(conOrigen: .applePay))
        let esperado = todas.filter { $0.origen == .applePay }.map(\.fecha).max()
        #expect(ultimo.count == 1)
        #expect(ultimo.first?.fecha == esperado)
        #expect(try contexto.fetch(Consultas.unaCualquiera).count == 1)

        let vacio = ModelContext(Almacen.crearContenedor(enMemoria: true))
        #expect(try vacio.fetch(Consultas.unaCualquiera).isEmpty)
        #expect(try vacio.fetch(Consultas.ultima(conOrigen: .applePay)).isEmpty)
    }
}
