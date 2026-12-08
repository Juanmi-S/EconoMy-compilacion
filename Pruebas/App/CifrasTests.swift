import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Auditoría, B1: editar una operación y guardarla sin tocar nada multiplicaba por mil las
/// cifras con tres decimales, y recortaba las de más de tres.
@MainActor
@Suite("Cifras en los formularios")
struct CifrasTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now

    @Test("Lo que un formulario enseña es lo que vuelve a guardar", arguments: [
        "0.125", "3.125", "12.345", "0.00012345", "1234567.891", "55800", "99.99", "1.575134",
    ])
    func idaYVuelta(texto: String) throws {
        let valor = try #require(Decimal(string: texto, locale: Locale(identifier: "en_US_POSIX")))
        let enElCampo = Formato.editable(valor)
        #expect(!enElCampo.contains("."))
        #expect(LectorDeImportes.tecleado(enElCampo) == valor)
    }

    @Test("Una operación guardada vuelve del almacén con su cantidad exacta y editable")
    func operacionGuardada() throws {
        let posix = Locale(identifier: "en_US_POSIX")
        let cantidad = try #require(Decimal(string: "0.125", locale: posix))
        let precio = try #require(Decimal(string: "32.004", locale: posix))
        let contenedor = Almacen.crearContenedor(enMemoria: true)
        let escritura = ModelContext(contenedor)
        escritura.insert(OperacionGuardada(Operacion(
            activoID: UUID(), fecha: hoy, tipo: .compra, cantidad: cantidad, precio: precio)))
        try escritura.save()

        let lectura = ModelContext(contenedor)
        let guardada = try #require(try lectura.fetch(FetchDescriptor<OperacionGuardada>()).first)
        // Lo mismo que hace el formulario al abrirse y al guardar.
        #expect(LectorDeImportes.tecleado(Formato.editable(guardada.cantidad)) == cantidad)
        #expect(LectorDeImportes.tecleado(Formato.editable(guardada.precio)) == precio)
    }
}
