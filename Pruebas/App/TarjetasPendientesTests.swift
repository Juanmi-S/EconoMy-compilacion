import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 6.13: un pago con una tarjeta sin asociar hace que la app pida asociarla al abrirse,
/// y una cuenta lleva una sola meta.
@MainActor
@Suite("Tarjetas sin asociar y metas por cuenta")
struct TarjetasPendientesTests {
    private func momento(_ dia: Int, _ hora: Int = 12) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: dia, hour: hora)) ?? .now
    }

    private struct Base {
        let contexto: ModelContext
        let nomina: Cuenta
        let ahorro: Cuenta
        let ajustes: UserDefaults
    }

    private func preparar() throws -> Base {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let nomina = Cuenta(
            nombre: "Nómina", entidad: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: momento(1),
            tarjetas: [Tarjeta(nombre: "Débito Azul")])
        let ahorro = Cuenta(nombre: "Ahorro", entidad: "Banco Azul", tipo: .remunerada, fechaSaldoInicial: momento(1))
        contexto.insert(CuentaGuardada(nomina, orden: 0))
        contexto.insert(CuentaGuardada(ahorro, orden: 1))
        try contexto.save()
        let ajustes = try #require(UserDefaults(suiteName: "tarjetas-\(UUID().uuidString)"))
        return Base(contexto: contexto, nomina: nomina, ahorro: ahorro, ajustes: ajustes)
    }

    @discardableResult
    private func pago(_ dia: Int, _ importe: Decimal, tarjeta: String?, en contexto: ModelContext) throws -> UUID {
        let movimiento = Movimiento(
            fecha: momento(dia), importe: importe, comercio: "Kiosco", origen: .applePay, estado: .porRevisar,
            tarjeta: tarjeta)
        contexto.insert(MovimientoGuardado(movimiento))
        try contexto.save()
        return movimiento.id
    }

    private func cuentaDe(_ id: UUID, en contexto: ModelContext) throws -> UUID? {
        try #require(try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).first { $0.id == id }).cuentaID
    }

    @Test("Un pago con una tarjeta que no es de ninguna cuenta pide asociarla; al elegir la cuenta, la tarjeta y sus pagos pasan a ella")
    func asociar() throws {
        let base = try preparar()
        let primero = try pago(3, -10, tarjeta: "Visa Oro", en: base.contexto)
        let segundo = try pago(4, -5, tarjeta: "VISA ORO", en: base.contexto)
        let conocido = try pago(4, -7, tarjeta: nil, en: base.contexto)

        let pendientes = TarjetasPendientes.revisar(en: base.contexto, ajustes: base.ajustes)
        #expect(pendientes.count == 1)
        let tarjeta = try #require(pendientes.first)
        #expect(tarjeta.nombre == "VISA ORO")
        #expect(tarjeta.pagos == [segundo, primero])

        #expect(TarjetasPendientes.asociar(tarjeta, a: base.nomina.id, en: base.contexto))

        // Lo guardado, leído con otro contexto.
        let lectura = ModelContext(base.contexto.container)
        let cuentas = try lectura.fetch(FetchDescriptor<CuentaGuardada>())
        let nomina = try #require(cuentas.first { $0.id == base.nomina.id })
        #expect(nomina.tarjetas.map(\.nombre) == ["Débito Azul", "VISA ORO"])
        #expect(try cuentaDe(primero, en: lectura) == base.nomina.id)
        #expect(try cuentaDe(segundo, en: lectura) == base.nomina.id)
        // El pago sin nombre de tarjeta sigue como estaba.
        #expect(try cuentaDe(conocido, en: lectura) == nil)

        // El saldo de la cuenta baja con sus pagos, y ya no hay nada que preguntar.
        let movimientos = try lectura.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
        #expect(Saldos.saldo(de: nomina.nucleo, movimientos: movimientos, al: momento(5)) == Decimal(985))
        #expect(TarjetasPendientes.revisar(en: base.contexto, ajustes: base.ajustes).isEmpty)

        // El siguiente pago con esa tarjeta ya entra con su cuenta.
        let cuentasAhora = cuentas.map(\.nucleo)
        #expect(AsignadorDeCuenta.cuenta(paraTarjeta: "Visa Oro", en: cuentasAhora)?.id == base.nomina.id)
    }

    @Test("Si la tarjeta se asocia en Ajustes, al abrir la app sus pagos pasan solos a la cuenta")
    func asociadaEnAjustes() throws {
        let base = try preparar()
        let suelto = try pago(3, -10, tarjeta: "Crédito Verde", en: base.contexto)
        #expect(TarjetasPendientes.revisar(en: base.contexto, ajustes: base.ajustes).map(\.nombre) == ["Crédito Verde"])

        // El usuario la añade a mano a la cuenta de ahorro.
        let ahorro = try #require(try base.contexto.fetch(FetchDescriptor<CuentaGuardada>()).first { $0.id == base.ahorro.id })
        ahorro.tarjetas = [Tarjeta(nombre: "Crédito Verde")]
        try base.contexto.save()

        #expect(TarjetasPendientes.revisar(en: base.contexto, ajustes: base.ajustes).isEmpty)
        #expect(try cuentaDe(suelto, en: ModelContext(base.contexto.container)) == base.ahorro.id)
    }

    @Test("«No preguntar por esta tarjeta» se recuerda, y la otra tarjeta se sigue pidiendo")
    func noPreguntar() throws {
        let base = try preparar()
        let suelto = try pago(3, -10, tarjeta: "Visa Oro", en: base.contexto)
        try pago(4, -3, tarjeta: "Crédito Verde", en: base.contexto)

        let pendientes = TarjetasPendientes.revisar(en: base.contexto, ajustes: base.ajustes)
        #expect(pendientes.map(\.nombre) == ["Crédito Verde", "Visa Oro"])
        let oro = try #require(pendientes.last)
        TarjetasPendientes.noPreguntar(por: oro, en: base.ajustes)

        #expect(TarjetasPendientes.descartadas(en: base.ajustes) == ["visa oro"])
        #expect(TarjetasPendientes.revisar(en: base.contexto, ajustes: base.ajustes).map(\.nombre) == ["Crédito Verde"])
        // Su pago se queda sin cuenta.
        #expect(try cuentaDe(suelto, en: base.contexto) == nil)
    }

    @Test("No se asocia a una cuenta archivada ni a una que ya no existe")
    func cuentaQueNoVale() throws {
        let base = try preparar()
        try pago(3, -10, tarjeta: "Visa Oro", en: base.contexto)
        let tarjeta = try #require(TarjetasPendientes.revisar(en: base.contexto, ajustes: base.ajustes).first)

        #expect(!TarjetasPendientes.asociar(tarjeta, a: UUID(), en: base.contexto))
        let ahorro = try #require(try base.contexto.fetch(FetchDescriptor<CuentaGuardada>()).first { $0.id == base.ahorro.id })
        ahorro.archivada = true
        try base.contexto.save()
        #expect(!TarjetasPendientes.asociar(tarjeta, a: base.ahorro.id, en: base.contexto))
        #expect(ahorro.tarjetas.isEmpty)
        #expect(TarjetasPendientes.revisar(en: base.contexto, ajustes: base.ajustes).count == 1)
    }

    @Test("La hoja dice con qué tarjeta se ha pagado y cuántas veces")
    func explicacion() {
        let una = TarjetaSinAsociar(nombre: "Visa Oro", pagos: [UUID()], ultimoPago: momento(4))
        let tres = TarjetaSinAsociar(nombre: "Visa Oro", pagos: [UUID(), UUID(), UUID()], ultimoPago: momento(4))
        #expect(TarjetasPendientes.explicacion(una).hasPrefix("Has hecho un pago con Apple Pay con la tarjeta «Visa Oro»"))
        #expect(TarjetasPendientes.explicacion(una).hasSuffix("el pago pasa a esa cuenta."))
        #expect(TarjetasPendientes.explicacion(tres).hasPrefix("Has hecho 3 pagos con Apple Pay con la tarjeta «Visa Oro»"))
        #expect(TarjetasPendientes.explicacion(tres).hasSuffix("sus pagos pasan a esa cuenta."))
    }

    // MARK: Una cuenta, una sola meta

    @Test("La cuenta ya vinculada a una meta no se ofrece para otra; al editar la meta, la suya sí")
    func cuentaYaVinculada() throws {
        let base = try preparar()
        let viaje = MetaGuardada(Meta(nombre: "Viaje", objetivo: 2000, cuentaID: base.ahorro.id))
        base.contexto.insert(viaje)
        try base.contexto.save()
        let cuentas = try base.contexto.fetch(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        let metas = try base.contexto.fetch(FetchDescriptor<MetaGuardada>())

        // Meta nueva: «Ahorro» ya tiene la suya.
        #expect(FormularioMeta.cuentasParaElegir(cuentas, metas: metas, editando: nil).map(\.nombre) == ["Nómina"])
        // Al editar «Viaje», su cuenta sigue en la lista.
        #expect(FormularioMeta.cuentasParaElegir(cuentas, metas: metas, editando: viaje.id).map(\.nombre) == ["Nómina", "Ahorro"])

        #expect(FormularioMeta.pie(hayLibres: true) == "Lo ahorrado es el saldo de esa cuenta. Cada cuenta lleva una sola meta.")
        #expect(FormularioMeta.pie(hayLibres: false).hasPrefix("Cada cuenta lleva una sola meta, y todas las tuyas tienen ya la suya."))
    }
}
