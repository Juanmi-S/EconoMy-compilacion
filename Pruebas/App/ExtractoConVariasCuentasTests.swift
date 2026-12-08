import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 6.5: un archivo de Norma 43 con varias cuentas. Cada cuenta del archivo va sola a la
/// cuenta de la app que tiene apuntado su número; si ninguna lo tiene, se elige, y queda apuntado.
@MainActor
@Suite("Un extracto con varias cuentas")
struct ExtractoConVariasCuentasTests {
    private let contenedor = Almacen.crearContenedor(enMemoria: true)
    private static let inicio = Calendar.madrid.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 12)) ?? .now

    private let nomina = Cuenta(
        nombre: "Nómina", fechaSaldoInicial: ExtractoConVariasCuentasTests.inicio, iban: "ES12 3058 0001 34 1111111111")
    private let ahorro = Cuenta(nombre: "Ahorro", tipo: .remunerada, fechaSaldoInicial: ExtractoConVariasCuentasTests.inicio)
    private let efectivo = Cuenta(nombre: "Efectivo", tipo: .efectivo, fechaSaldoInicial: ExtractoConVariasCuentasTests.inicio)
    private var cuentas: [Cuenta] { [efectivo, nomina, ahorro] }

    // MARK: Un archivo de Norma 43 inventado

    private func registro(_ partes: String...) -> String {
        partes.joined().padding(toLength: 80, withPad: " ", startingAt: 0)
    }

    private func cifras(_ valor: Int, _ ancho: Int) -> String {
        let texto = String(valor)
        return String(repeating: "0", count: max(0, ancho - texto.count)) + texto
    }

    private func alfa(_ texto: String, _ ancho: Int) -> String {
        texto.padding(toLength: ancho, withPad: " ", startingAt: 0)
    }

    /// Una cuenta con un solo cargo: saldo inicial, el apunte y su saldo final.
    private func cuenta(_ numero: String, saldo: Int, cargo: Int, concepto: String) -> [String] {
        [
            registro("11", "3058", "0001", numero, "261101", "261130", "2", cifras(saldo, 14), "978", "3",
                     alfa("CUENTA DE PRUEBA", 26)),
            registro("22", "    ", "0001", "261103", "261103", "12", "000", "1", cifras(cargo, 14),
                     cifras(0, 10), alfa("", 12), alfa("", 16)),
            registro("23", "01", alfa(concepto, 38), alfa("", 38)),
            registro("33", "3058", "0001", numero, cifras(1, 5), cifras(cargo, 14), cifras(0, 5), cifras(0, 14),
                     "2", cifras(saldo - cargo, 14), "978"),
        ]
    }

    private func archivo() throws -> [ExtractoLeido] {
        let registros = cuenta("1111111111", saldo: 100_000, cargo: 4765, concepto: "COMPRA TARJ. 5678 SUPER LA PLAZA")
            + cuenta("2222222222", saldo: 50_000, cargo: 250, concepto: "COMISION DE MANTENIMIENTO")
            + [registro("88", String(repeating: "9", count: 18), cifras(8, 6))]
        return try LectorDeExtractos.leer(Data(registros.joined(separator: "\r\n").utf8), nombre: "extracto.n43")
    }

    private func deLaApp(_ leido: ExtractoLeido, recordadas: [String: String] = [:], ultima: String = "") -> UUID? {
        VistaImportarExtracto.cuentaDeLaApp(para: leido.extracto, cuentas: cuentas, recordadas: recordadas, ultima: ultima)
    }

    // MARK: Pruebas

    @Test("Cada cuenta del archivo va a la cuenta de la app que tiene su número; la que no, se elige")
    func reparto() throws {
        let leidos = try archivo()
        #expect(leidos.count == 2)
        // La primera tiene el IBAN apuntado en Nómina. La segunda no la conoce nadie: se elige.
        #expect(deLaApp(leidos[0]) == nomina.id)
        #expect(deLaApp(leidos[1]) == nil)
        // Con varias cuentas en el archivo no vale «la última que usé»: la vista no la pasa.
        // Lo que se eligió la otra vez para ese número, sí.
        #expect(deLaApp(leidos[1], recordadas: ["3058 0001 2222222222": ahorro.id.uuidString]) == ahorro.id)
        // El número manda sobre lo recordado y sobre la última.
        #expect(deLaApp(leidos[0], recordadas: ["3058 0001 1111111111": ahorro.id.uuidString], ultima: efectivo.id.uuidString)
            == nomina.id)
        // Un CSV, sin número: la última que se usó, si sigue existiendo.
        let csv = Extracto(lineas: [])
        #expect(VistaImportarExtracto.cuentaDeLaApp(
            para: csv, cuentas: cuentas, recordadas: [:], ultima: ahorro.id.uuidString) == ahorro.id)
        #expect(VistaImportarExtracto.cuentaDeLaApp(
            para: csv, cuentas: cuentas, recordadas: [:], ultima: UUID().uuidString) == nil)
    }

    @Test("Al elegir a mano, el número del archivo queda apuntado en la cuenta, y la próxima vez va sola")
    func quedaApuntado() throws {
        let leidos = try archivo()
        let numero = try #require(leidos[1].extracto.cuenta)
        #expect(VistaImportarExtracto.convieneApuntar(numero, en: ahorro, cuentas: cuentas))
        // Una cuenta que ya tiene número no se toca, y un número que ya tiene otra tampoco se repite.
        #expect(!VistaImportarExtracto.convieneApuntar(numero, en: nomina, cuentas: cuentas))
        let delPrimero = try #require(leidos[0].extracto.cuenta)
        #expect(!VistaImportarExtracto.convieneApuntar(delPrimero, en: ahorro, cuentas: cuentas))
        #expect(!VistaImportarExtracto.convieneApuntar("  ", en: ahorro, cuentas: cuentas))

        var apuntada = ahorro
        apuntada.iban = numero
        let ahora = VistaImportarExtracto.cuentaDeLaApp(
            para: leidos[1].extracto, cuentas: [efectivo, nomina, apuntada], recordadas: [:], ultima: "")
        #expect(ahora == ahorro.id)
    }

    @Test("Importadas las dos, cada línea acaba en su cuenta")
    func cadaLineaEnSuCuenta() throws {
        let contexto = ModelContext(contenedor)
        var conNumero = ahorro
        conNumero.iban = "3058 0001 2222222222"
        let enLaApp = [efectivo, nomina, conNumero]
        for (orden, cuenta) in enLaApp.enumerated() { contexto.insert(CuentaGuardada(cuenta, orden: orden)) }
        try contexto.save()

        for leido in try archivo() {
            let destino = try #require(VistaImportarExtracto.cuentaDeLaApp(
                para: leido.extracto, cuentas: enLaApp, recordadas: [:], ultima: ""))
            let guardados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
            let conciliacion = Conciliador.conciliar(leido.extracto.lineas, cuentaID: destino, existentes: guardados)
            #expect(try Importador.guardar(
                conciliacion.revisada(), cuenta: destino, archivo: leido.nombreArchivo, en: contexto) == 1)
        }

        let movimientos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(movimientos.count == 2)
        #expect(movimientos.first { $0.conceptoOriginal.contains("SUPER LA PLAZA") }?.cuentaID == nomina.id)
        #expect(movimientos.first { $0.conceptoOriginal.contains("COMISION") }?.cuentaID == ahorro.id)
        #expect(movimientos.allSatisfy { $0.cuentaID != efectivo.id })
        // Y cada importación queda apuntada con su cuenta, para poder deshacerla por separado.
        let lotes = try contexto.fetch(FetchDescriptor<LoteGuardado>())
        #expect(Set(lotes.map(\.cuentaID)) == [nomina.id, ahorro.id])
        #expect(lotes.allSatisfy { $0.archivo == "extracto.n43" && $0.creadas == 1 })
    }

    @Test("La ficha de la cuenta guarda el número que se escribe, y la copia de seguridad lo lleva")
    func enLaCuenta() throws {
        let contexto = ModelContext(contenedor)
        let guardada = CuentaGuardada(ahorro)
        contexto.insert(guardada)
        guardada.iban = "ES12 3058 0001 34 2222222222"
        try contexto.save()

        let leida = try #require(try ModelContext(contenedor).fetch(FetchDescriptor<CuentaGuardada>()).first)
        #expect(leida.nucleo.iban == "ES12 3058 0001 34 2222222222")
        let encontrada = AsignadorDeCuenta.cuenta(paraNumero: "3058 0001 2222222222", en: [leida.nucleo])
        #expect(encontrada?.id == ahorro.id)
    }
}
