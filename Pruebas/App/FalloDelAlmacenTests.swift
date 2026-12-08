import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 4.5: si la base de datos no abre, queda en pantalla el código del error (dominio y
/// número), que no lleva ningún dato del usuario, y se puede sacar el archivo.
@MainActor
@Suite("Fallo al abrir el almacén")
struct FalloDelAlmacenTests {
    /// Una carpeta nueva para cada prueba, que se borra al acabar.
    private func carpeta() throws -> URL {
        let carpeta = URL.temporaryDirectory.appending(path: "almacen-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        return carpeta
    }

    @Test("Un archivo que no es una base de datos no abre, y deja su código")
    func archivoRoto() throws {
        let carpeta = try carpeta()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let archivo = carpeta.appending(path: "roto.store")
        try Data(repeating: 0x41, count: 8_192).write(to: archivo)

        var fallo: FalloDelAlmacen?
        do {
            _ = try Almacen.abrir(en: archivo)
        } catch {
            fallo = FalloDelAlmacen(error)
        }
        let leido = try #require(fallo, "Un archivo roto se ha abierto como si nada")
        #expect(!leido.codigos.isEmpty)
        // Cada línea de error acaba en su número.
        #expect(leido.codigos.contains { $0.split(separator: " ").last.flatMap { Int($0) } != nil })
        // El archivo sigue donde estaba, sin tocar, y se puede exportar.
        #expect(try Data(contentsOf: archivo) == Data(repeating: 0x41, count: 8_192))
        #expect(Almacen.archivos(de: archivo).contains { $0.lastPathComponent == "roto.store" })
    }

    @Test("El código lleva el dominio y el número de cada error encadenado, y nada más")
    func codigos() {
        let deAbajo = NSError(domain: "NSSQLiteErrorDomain", code: 26, userInfo: [NSFilePathErrorKey: "/ruta/secreta.store"])
        let deArriba = NSError(
            domain: NSCocoaErrorDomain, code: 134_110,
            userInfo: [NSUnderlyingErrorKey: deAbajo, NSLocalizedDescriptionKey: "Super La Plaza 30,00 €"])
        let fallo = FalloDelAlmacen(deArriba)
        #expect(fallo.codigos == ["NSCocoaErrorDomain 134110", "NSSQLiteErrorDomain 26"])
        #expect(fallo.texto == "NSCocoaErrorDomain 134110\nNSSQLiteErrorDomain 26")
    }

    @Test("Un almacén sano se abre, se cierra y se vuelve a abrir con sus datos")
    func abrirYReabrir() throws {
        let carpeta = try carpeta()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let archivo = carpeta.appending(path: "datos.store")
        let dia = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now
        do {
            let contexto = ModelContext(try Almacen.abrir(en: archivo))
            contexto.insert(MovimientoGuardado(Movimiento(fecha: dia, importe: -30, comercio: "Super La Plaza")))
            try contexto.save()
        }
        let contexto = ModelContext(try Almacen.abrir(en: archivo))
        let leidos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(leidos.map(\.comercio) == ["Super La Plaza"])
        #expect(Almacen.archivos(de: archivo).first?.lastPathComponent == "datos.store")
    }

    @Test("La pantalla dice que no se ha perdido nada y qué hacer")
    func textos() {
        #expect(VistaFalloDelAlmacen.explicacion.contains("No borres la app"))
        #expect(VistaFalloDelAlmacen.queHacer.hasPrefix("Cierra EconoMy del todo y vuelve a abrirla."))
    }
}
