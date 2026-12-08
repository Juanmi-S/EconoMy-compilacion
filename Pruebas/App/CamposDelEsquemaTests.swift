import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 4.1: cada campo nuevo del esquema se guarda y se lee, y la copia de seguridad los
/// lleva todos.
@MainActor
@Suite("Campos nuevos del esquema")
struct CamposDelEsquemaTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now

    private func dia(_ numero: Int) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: numero, hour: 12)) ?? .now
    }

    /// Guarda con un contexto y lee con otro: lo leído sale del almacén.
    private func almacen(_ llenar: (ModelContext) -> Void) throws -> ModelContext {
        let contenedor = Almacen.crearContenedor(enMemoria: true)
        let escritura = ModelContext(contenedor)
        llenar(escritura)
        try escritura.save()
        return ModelContext(contenedor)
    }

    @Test("Una cuenta guarda sus tarjetas, su IBAN y las columnas de sus extractos")
    func cuenta() throws {
        let original = Cuenta(
            nombre: "Nómina", entidad: "Banco Azul", tipo: .corriente, saldoInicial: 1500, fechaSaldoInicial: dia(1),
            tarjetas: [Tarjeta(nombre: "Visa Azul", ultimos4: "1234"), Tarjeta(nombre: "Débito", ultimos4: "5678")],
            iban: "ES0000000000000000000000",
            mapaDeColumnas: MapaDeColumnas(fecha: 0, fechaValor: 1, concepto: 2, cargo: 3, abono: 4, saldo: 5))
        let lectura = try almacen { $0.insert(CuentaGuardada(original)) }
        let leidas = try lectura.fetch(FetchDescriptor<CuentaGuardada>())
        #expect(leidas.map(\.nucleo) == [original])
    }

    @Test("Cambiar las tarjetas de una cuenta guardada se conserva")
    func cambiarTarjetas() throws {
        let contenedor = Almacen.crearContenedor(enMemoria: true)
        let escritura = ModelContext(contenedor)
        let cuenta = Cuenta(nombre: "Nómina", entidad: "Banco Azul", tipo: .corriente, saldoInicial: 0, fechaSaldoInicial: dia(1))
        escritura.insert(CuentaGuardada(cuenta))
        try escritura.save()

        let guardada = try #require(try escritura.fetch(FetchDescriptor<CuentaGuardada>()).first)
        #expect(guardada.tarjetas.isEmpty)
        #expect(guardada.mapaDeColumnas == nil)
        guardada.tarjetas = [Tarjeta(nombre: "Visa Azul", ultimos4: "1234")]
        guardada.mapaDeColumnas = MapaDeColumnas(fecha: 0, concepto: 1, importe: 2)
        try escritura.save()

        let lectura = ModelContext(contenedor)
        let leida = try #require(try lectura.fetch(FetchDescriptor<CuentaGuardada>()).first)
        #expect(leida.tarjetas == [Tarjeta(nombre: "Visa Azul", ultimos4: "1234")])
        #expect(leida.mapaDeColumnas == MapaDeColumnas(fecha: 0, concepto: 1, importe: 2))
    }

    @Test("Una importación guarda las transacciones que cambió, con el importe exacto")
    func lote() throws {
        let anterior = Movimiento(
            fecha: dia(3), importe: try #require(Decimal(string: "-12.35")), comercio: "Super La Plaza",
            origen: .applePay, estado: .porRevisar, cuentaID: UUID(), tarjeta: "Visa Azul")
        let original = LoteDeImportacion(
            fecha: hoy, cuentaID: anterior.cuentaID, archivo: "extracto-noviembre.csv", creadas: 42, anteriores: [anterior])
        let lectura = try almacen { $0.insert(LoteGuardado(original)) }
        let leidos = try lectura.fetch(FetchDescriptor<LoteGuardado>())
        #expect(leidos.map(\.nucleo) == [original])
    }

    @Test("Un ajuste de un pago recurrente se guarda entero, y uno casi vacío también")
    func ajusteRecurrente() throws {
        let completo = AjusteRecurrente(
            recurrente: "netflix|mensual", comercio: "Netflix", importe: try #require(Decimal(string: "-13.99")),
            periodicidad: .mensual, proximaFecha: dia(28), categoriaID: UUID(), cuentaID: UUID(), creadoEn: dia(2))
        let descartado = AjusteRecurrente(recurrente: "gimnasio|mensual", descartado: true, creadoEn: dia(3))
        let lectura = try almacen {
            $0.insert(AjusteRecurrenteGuardado(completo))
            $0.insert(AjusteRecurrenteGuardado(descartado))
        }
        let leidos = try lectura.fetch(FetchDescriptor<AjusteRecurrenteGuardado>(sortBy: [SortDescriptor(\.creadoEn)]))
        #expect(leidos.map(\.nucleo) == [completo, descartado])
    }

    @Test("El pago que llega del Atajo guarda el nombre de la tarjeta")
    func tarjetaDelPago() throws {
        let cuenta = Cuenta(
            nombre: "Nómina", entidad: "Banco Azul", tipo: .corriente, saldoInicial: 0, fechaSaldoInicial: dia(1),
            tarjetas: [Tarjeta(nombre: "Visa Azul", ultimos4: "1234")])
        let pago = Movimiento(
            fecha: dia(5), importe: -20, comercio: "Bar Central", origen: .applePay, cuentaID: cuenta.id,
            tarjeta: "Tarjeta nueva")
        let lectura = try almacen { $0.insert(MovimientoGuardado(pago)) }
        let leido = try #require(try lectura.fetch(FetchDescriptor<MovimientoGuardado>()).first)
        #expect(leido.tarjeta == "Tarjeta nueva")
        #expect(leido.loteID == nil)
        #expect(!leido.traspasoManual)
    }

    @Test("La copia de seguridad lleva los campos nuevos y al restaurarla vuelven")
    func copiaDeSeguridad() throws {
        let cuenta = Cuenta(
            nombre: "Nómina", entidad: "Banco Azul", tipo: .corriente, saldoInicial: 100, fechaSaldoInicial: dia(1),
            tarjetas: [Tarjeta(nombre: "Visa Azul", ultimos4: "1234")], iban: "ES0000000000000000000000",
            mapaDeColumnas: MapaDeColumnas(fecha: 0, concepto: 1, importe: 2))
        let lote = LoteDeImportacion(fecha: dia(10), cuentaID: cuenta.id, archivo: "extracto.csv", creadas: 1)
        let importado = Movimiento(
            fecha: dia(4), importe: -30, comercio: "Super La Plaza", origen: .importacion, cuentaID: cuenta.id, lote: lote.id)
        let traspaso = Movimiento(
            fecha: dia(6), importe: -200, comercio: "A la cuenta de ahorro", cuentaID: cuenta.id, traspasoManual: true)
        let pago = Movimiento(
            fecha: dia(7), importe: -9, comercio: "Bar Central", origen: .applePay, cuentaID: cuenta.id, tarjeta: "Visa Azul")
        let ajuste = AjusteRecurrente(recurrente: "netflix|mensual", descartado: true, creadoEn: dia(8))
        let ticket = Ticket(comercio: "Super La Plaza", fecha: dia(4), total: 30, lineas: [])
        let creadoEn = dia(9)

        let origen = try almacen {
            $0.insert(CuentaGuardada(cuenta))
            for movimiento in [importado, traspaso, pago] { $0.insert(MovimientoGuardado(movimiento)) }
            $0.insert(LoteGuardado(lote))
            $0.insert(AjusteRecurrenteGuardado(ajuste))
            $0.insert(TicketGuardado(ticket, movimientoID: importado.id, creadoEn: creadoEn))
        }
        // Ajustes propios de la prueba: no se tocan los `UserDefaults` del simulador.
        let ajustes = try #require(UserDefaults(suiteName: "campos-esquema-\(UUID().uuidString)"))
        // Pasa por el archivo, como una copia de verdad.
        let copia = try CopiaDeSeguridad.decodificar(try Copias.crear(contexto: origen, ajustes: ajustes).codificar())
        #expect(copia.lotes == [lote])
        #expect(copia.ajustesRecurrentes == [ajuste])

        let destino = ModelContext(Almacen.crearContenedor(enMemoria: true))
        // Lo que hubiera antes desaparece, también lo nuevo.
        destino.insert(LoteGuardado(LoteDeImportacion(fecha: dia(1), cuentaID: nil, archivo: "viejo.csv")))
        destino.insert(AjusteRecurrenteGuardado(AjusteRecurrente(recurrente: "viejo")))
        try destino.save()
        try Copias.restaurar(copia, en: destino, red: .dePrueba(), ajustes: ajustes)

        let cuentas = try destino.fetch(FetchDescriptor<CuentaGuardada>())
        #expect(cuentas.map(\.nucleo) == [cuenta])
        let movimientos = try destino.fetch(FetchDescriptor<MovimientoGuardado>(sortBy: [SortDescriptor(\.fecha)]))
        #expect(movimientos.map(\.nucleo) == [importado, traspaso, pago])
        #expect(try destino.fetch(FetchDescriptor<LoteGuardado>()).map(\.nucleo) == [lote])
        #expect(try destino.fetch(FetchDescriptor<AjusteRecurrenteGuardado>()).map(\.nucleo) == [ajuste])
        // El ticket conserva cuándo se guardó, no la hora de la restauración.
        #expect(try destino.fetch(FetchDescriptor<TicketGuardado>()).map(\.creadoEn) == [creadoEn])
    }
}
