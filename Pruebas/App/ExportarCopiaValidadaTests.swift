import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Auditoría, I1: al exportar, la copia pasa la misma validación que al restaurar. Si no la pasa
/// se avisa y queda en el registro de diagnóstico, pero la copia se puede exportar igualmente.
@MainActor
@Suite("Exportar una copia la comprueba", .serialized)
struct ExportarCopiaValidadaTests {
    private let dia = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12)) ?? .now

    @Test("Una copia que se podría restaurar no avisa de nada")
    func copiaBuena() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        contexto.insert(MovimientoGuardado(Movimiento(fecha: dia, importe: -5, comercio: "Bar Central")))
        try contexto.save()
        let registro = Diagnostico(archivo: nil)

        // El `try`, fuera de la comparación: dentro de `#expect` con «==» no compila.
        let copia = try Copias.crear(contexto: contexto)
        #expect(Copias.avisoAlExportar(copia, registro: registro) == nil)
        #expect(registro.registro.entradas.isEmpty)
    }

    @Test("Con dos transacciones del mismo id avisa de qué falla y qué hacer, lo anota, y aun así se puede exportar")
    func copiaQueNoSeRestauraria() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let repetido = UUID()
        contexto.insert(MovimientoGuardado(Movimiento(id: repetido, fecha: dia, importe: -5, comercio: "Bar Central")))
        contexto.insert(MovimientoGuardado(Movimiento(id: repetido, fecha: dia, importe: -5, comercio: "Bar Central")))
        try contexto.save()
        let registro = Diagnostico(archivo: nil)
        let copia = try Copias.crear(contexto: contexto)

        let aviso = try #require(Copias.avisoAlExportar(copia, registro: registro))
        #expect(aviso.hasPrefix("La copia se ha guardado, pero puede que no se deje restaurar. "))
        #expect(!aviso.contains("  "))
        #expect(!aviso.contains("Código"))
        #expect(aviso.contains("repetidos en las transacciones"))
        #expect(aviso.contains("haz otra copia"))
        #expect(registro.registro.entradas.map(\.operacion) == [.copiaDeSeguridad])
        // Con cierre y no con `\.esError`: dentro de `#expect`, la ruta de clave como argumento no compila.
        #expect(registro.registro.entradas.allSatisfy { $0.esError })
        // Sin ningún dato del usuario en el registro.
        let codificado = try registro.registro.codificado()
        let json = try #require(String(data: codificado, encoding: .utf8))
        #expect(!json.contains("Bar Central"))

        // Se puede exportar igualmente, y es justo la copia que luego se niega a restaurar.
        let datos = try copia.codificar()
        #expect(throws: ProblemaDeCopia.repetido(.movimientos)) { _ = try Copias.abrir(datos) }
    }
}
