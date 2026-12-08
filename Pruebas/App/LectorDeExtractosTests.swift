import EconoMyCore
import Foundation
import Synchronization
import Testing
@testable import EconoMy

/// Auditoría: de un archivo de Norma 43 con varias cuentas solo se importaba la primera.
@MainActor
@Suite("Leer el archivo de un extracto")
struct LectorDeExtractosTests {

    /// Un registro de Norma 43: las partes juntas, rellenado con espacios hasta 80.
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

    /// Una cuenta inventada con un solo apunte: saldo inicial, un cargo y su saldo final.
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

    @Test("Un archivo de Norma 43 con dos cuentas da dos extractos, cada uno con lo suyo")
    func dosCuentas() throws {
        let registros = cuenta("1111111111", saldo: 100_000, cargo: 4765, concepto: "COMPRA TARJ. 5678 SUPER LA PLAZA")
            + cuenta("2222222222", saldo: 50_000, cargo: 250, concepto: "COMISION DE MANTENIMIENTO")
            + [registro("88", String(repeating: "9", count: 18), cifras(8, 6))]
        let datos = Data(registros.joined(separator: "\r\n").utf8)

        let leidos = try LectorDeExtractos.leer(datos, nombre: "extracto.n43")
        #expect(leidos.map(\.extracto.cuenta) == ["3058 0001 1111111111", "3058 0001 2222222222"])
        #expect(leidos.map(\.extracto.lineas.count) == [1, 1])
        #expect(leidos.map(\.extracto.lineas.first?.concepto) == ["COMPRA TARJ. 5678 SUPER LA PLAZA", "COMISION DE MANTENIMIENTO"])
        #expect(leidos.map(\.extracto.saldoFinal) == [Decimal(95_235) / 100, Decimal(49_750) / 100])
        #expect(leidos.allSatisfy { $0.formato == "Norma 43" && $0.nombreArchivo == "extracto.n43" })
        #expect(leidos.allSatisfy { $0.extracto.avisos.isEmpty })
    }

    @Test("Un CSV da un solo extracto")
    func csv() throws {
        let datos = Data("Fecha;Concepto;Importe\n01/11/2026;CAFE;-1,50\n02/11/2026;NOMINA;1.850,00".utf8)
        let leidos = try LectorDeExtractos.leer(datos, nombre: "extracto.csv")
        #expect(leidos.count == 1)
        #expect(leidos.first?.formato == "CSV")
        #expect(leidos.first?.extracto.lineas.map(\.importe) == [Decimal(-15) / 10, 1850])
    }

    @Test("Leer el archivo de un extracto no ocupa el hilo de la pantalla")
    func leerArchivoFueraDelHiloPrincipal() async throws {
        let archivo = FileManager.default.temporaryDirectory.appending(path: "extracto-\(UUID().uuidString).csv")
        try Data("Fecha;Concepto;Importe\n01/11/2026;CAFE;-1,50".utf8).write(to: archivo)
        defer { try? FileManager.default.removeItem(at: archivo) }

        let enElPrincipal = Mutex<Bool?>(nil)
        let leidos = try await LectorDeExtractos.leer(archivo) { enElPrincipal.withLock { $0 = Thread.isMainThread } }
        #expect(enElPrincipal.withLock { $0 } == false)
        #expect(leidos.count == 1)
    }

    @Test("Un archivo mayor que el tope se rechaza antes de leerlo")
    func archivoDemasiadoGrande() async throws {
        let archivo = FileManager.default.temporaryDirectory.appending(path: "enorme-\(UUID().uuidString).csv")
        FileManager.default.createFile(atPath: archivo.path(), contents: nil)
        defer { try? FileManager.default.removeItem(at: archivo) }
        let manejador = try FileHandle(forWritingTo: archivo)
        try manejador.truncate(atOffset: UInt64(LectorDeExtractos.tamañoMaximo + 1))
        try manejador.close()
        do {
            _ = try await LectorDeExtractos.leer(archivo)
            Issue.record("Se ha leído un archivo mayor que el tope")
        } catch {
            #expect(error as? ErrorDeArchivo == .demasiadoGrande)
        }
    }

    @Test("Un archivo enorme no se intenta leer, y el mensaje lo explica")
    func demasiadoGrande() {
        let enorme = Data(count: LectorDeExtractos.tamañoMaximo + 1)
        #expect(throws: ErrorDeArchivo.demasiadoGrande) {
            try LectorDeExtractos.leer(enorme, nombre: "enorme.csv")
        }
        #expect(LectorDeExtractos.mensaje(de: ErrorDeArchivo.demasiadoGrande).contains("20 MB"))
    }

    @Test("Un archivo de basura da un error con mensaje, no un cierre", arguments: [
        "", "   ", "A;B;C\n1;2;3", "Fecha;Concepto;Importe\n99/99/9999;X;abc", "\"\"\"\"\"", "11",
    ])
    func basura(texto: String) {
        do {
            _ = try LectorDeExtractos.leer(Data(texto.utf8), nombre: "basura.txt")
            Issue.record("Se ha leído un extracto de «\(texto)»")
        } catch {
            #expect(!LectorDeExtractos.mensaje(de: error).isEmpty)
        }
    }

    @Test("Los textos de la pantalla: una o varias líneas")
    func apuntes() {
        #expect(VistaImportarExtracto.apuntes(1) == "1 línea")
        #expect(VistaImportarExtracto.apuntes(12) == "12 líneas")
    }
}
