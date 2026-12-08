import Foundation
import Testing
import UIKit
@testable import EconoMy

/// Paso 5.7: los archivos de «Abrir en EconoMy» no se quedan dentro de la app, y lo que
/// entra tiene topes de tamaño, de páginas y de fotos.
@Suite("Archivos que llegan a la app")
struct ArchivosRecibidosTests {

    /// Una carpeta que hace de buzón y otra que hace de Archivos del usuario.
    private struct Carpetas {
        let raiz: URL
        let buzon: URL
        let delUsuario: URL

        func escribir(_ nombre: String, en carpeta: URL, bytes: Int = 64) throws -> URL {
            let url = carpeta.appending(path: nombre)
            try Data(repeating: 0x25, count: bytes).write(to: url)
            return url
        }

        func existe(_ url: URL) -> Bool {
            FileManager.default.fileExists(atPath: url.path)
        }
    }

    private func carpetasDePrueba() throws -> Carpetas {
        let raiz = FileManager.default.temporaryDirectory
            .appending(path: "recibidos-\(UUID().uuidString)", directoryHint: .isDirectory)
        let carpetas = Carpetas(
            raiz: raiz,
            buzon: raiz.appending(path: "Inbox", directoryHint: .isDirectory),
            delUsuario: raiz.appending(path: "Archivos", directoryHint: .isDirectory))
        try FileManager.default.createDirectory(at: carpetas.buzon, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: carpetas.delUsuario, withIntermediateDirectories: true)
        return carpetas
    }

    // MARK: La copia de «Abrir en EconoMy»

    @Test("En cuanto se lee el archivo, su copia desaparece: se importe o se cancele después")
    func seBorraAlLeer() async throws {
        let carpetas = try carpetasDePrueba()
        defer { try? FileManager.default.removeItem(at: carpetas.raiz) }
        let pdf = try carpetas.escribir("ticket.pdf", en: carpetas.buzon)
        let foto = try carpetas.escribir("ticket.jpg", en: carpetas.buzon)

        let delPDF = try await BuzonDeEntrada.recibir(pdf, carpetas: [carpetas.buzon])
        guard case .pdf(let datos) = delPDF else {
            Issue.record("Un .pdf tiene que llegar como PDF")
            return
        }
        #expect(datos.count == 64)
        #expect(!carpetas.existe(pdf))

        let deLaFoto = try await BuzonDeEntrada.recibir(foto, carpetas: [carpetas.buzon])
        guard case .imagenes(let fotos) = deLaFoto else {
            Issue.record("Un .jpg tiene que llegar como imagen")
            return
        }
        #expect(fotos.count == 1)
        #expect(!carpetas.existe(foto))
    }

    @Test("Un archivo enorme da error, no se carga y su copia también se borra")
    func enorme() async throws {
        let carpetas = try carpetasDePrueba()
        defer { try? FileManager.default.removeItem(at: carpetas.raiz) }
        let grande = try carpetas.escribir("enorme.pdf", en: carpetas.buzon, bytes: 2001)

        await #expect(throws: ErrorTicket.demasiadoGrande) {
            try await BuzonDeEntrada.recibir(grande, carpetas: [carpetas.buzon], tamanoMaximo: 2000)
        }
        #expect(!carpetas.existe(grande))

        // Justo en el tope, entra.
        let justo = try carpetas.escribir("justo.pdf", en: carpetas.buzon, bytes: 2000)
        _ = try await BuzonDeEntrada.recibir(justo, carpetas: [carpetas.buzon], tamanoMaximo: 2000)
        #expect(FuenteTicket.tamanoMaximo == 25 * 1024 * 1024)
        #expect(ErrorTicket.demasiadoGrande.errorDescription == "El archivo es demasiado grande para ser un ticket.")
    }

    @Test("Un archivo que no se puede leer da error y no deja nada")
    func ilegible() async throws {
        let carpetas = try carpetasDePrueba()
        defer { try? FileManager.default.removeItem(at: carpetas.raiz) }
        let fantasma = carpetas.buzon.appending(path: "no-existe.pdf")
        await #expect(throws: ErrorTicket.ilegible) {
            try await BuzonDeEntrada.recibir(fantasma, carpetas: [carpetas.buzon])
        }
    }

    @Test("Un archivo elegido en Archivos es del usuario: se lee y no se toca")
    func elOriginalNoSeToca() async throws {
        let carpetas = try carpetasDePrueba()
        defer { try? FileManager.default.removeItem(at: carpetas.raiz) }
        let original = try carpetas.escribir("factura.pdf", en: carpetas.delUsuario)

        _ = try await BuzonDeEntrada.recibir(original, carpetas: [carpetas.buzon])
        #expect(carpetas.existe(original))
        #expect(!BuzonDeEntrada.contiene(original, carpetas: [carpetas.buzon]))
        #expect(!BuzonDeEntrada.borrar(original, carpetas: [carpetas.buzon]))
        #expect(carpetas.existe(original))

        // Ni con una ruta que sale del buzón dando un rodeo, ni una carpeta de nombre parecido.
        let conRodeo = carpetas.buzon.appending(path: "../Archivos/factura.pdf")
        #expect(!BuzonDeEntrada.borrar(conRodeo, carpetas: [carpetas.buzon]))
        let parecida = carpetas.raiz.appending(path: "Inbox-otra", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: parecida, withIntermediateDirectories: true)
        let vecino = try carpetas.escribir("vecino.pdf", en: parecida)
        #expect(!BuzonDeEntrada.borrar(vecino, carpetas: [carpetas.buzon]))
        #expect(carpetas.existe(original))
        #expect(carpetas.existe(vecino))
    }

    @Test("El barrido borra lo que quedara en el buzón y nada más")
    func barrido() throws {
        let carpetas = try carpetasDePrueba()
        defer { try? FileManager.default.removeItem(at: carpetas.raiz) }
        let viejos = try ["uno.pdf", "dos.pdf", "tres.jpg"].map { try carpetas.escribir($0, en: carpetas.buzon) }
        let original = try carpetas.escribir("factura.pdf", en: carpetas.delUsuario)
        let sinCrear = carpetas.raiz.appending(path: "NoExiste", directoryHint: .isDirectory)

        #expect(BuzonDeEntrada.vaciar(carpetas: [carpetas.buzon, sinCrear]) == 3)
        for viejo in viejos { #expect(!carpetas.existe(viejo)) }
        #expect(carpetas.existe(original))
        #expect(BuzonDeEntrada.vaciar(carpetas: [carpetas.buzon, sinCrear]) == 0)
    }

    @Test("El buzón de la app es el de iOS: la carpeta Inbox de Documentos")
    func buzonDeLaApp() {
        let nombres = BuzonDeEntrada.carpetas.map(\.lastPathComponent)
        #expect(nombres.first == "Inbox")
        #expect(BuzonDeEntrada.carpetas.first?.deletingLastPathComponent().lastPathComponent == "Documents")
        #expect(nombres.allSatisfy { $0.hasSuffix("Inbox") })
    }

    // MARK: Topes

    private func pdf(paginas: Int) -> Data {
        let hoja = CGRect(x: 0, y: 0, width: 300, height: 400)
        return UIGraphicsPDFRenderer(bounds: hoja).pdfData { contexto in
            for numero in 1...paginas {
                contexto.beginPage()
                ("Página \(numero)" as NSString).draw(at: CGPoint(x: 20, y: 20), withAttributes: nil)
            }
        }
    }

    @Test("Un PDF con demasiadas páginas da error sin leerlo entero")
    func demasiadasPaginas() async {
        let largo = pdf(paginas: ImportadorDeTickets.maximoDePaginas + 1)
        await #expect(throws: ErrorTicket.demasiadasPaginas) {
            _ = try await ImportadorDeTickets.extraerTexto(.pdf(largo))
        }
        #expect(ImportadorDeTickets.maximoDePaginas == 20)
    }

    @Test("Demasiadas fotos para un ticket dan error antes de abrir ninguna")
    func demasiadasFotos() async {
        let fotos = Array(repeating: Data([1, 2, 3]), count: ImportadorDeTickets.maximoDeImagenes + 1)
        await #expect(throws: ErrorTicket.demasiadasImagenes) {
            _ = try await ImportadorDeTickets.extraerTexto(.imagenes(fotos))
        }
    }

    private func imagen(ancho: CGFloat, alto: CGFloat) -> UIImage {
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: ancho, height: alto), format: formato).image { contexto in
            UIColor.white.setFill()
            contexto.fill(CGRect(x: 0, y: 0, width: ancho, height: alto))
        }
    }

    @Test("La foto que se guarda de un ticket va reducida, sin deformarse")
    func fotoReducida() {
        let grande = ImportadorDeTickets.reducida(imagen(ancho: 4000, alto: 6000))
        #expect(grande.size.width * grande.scale == 1600)
        #expect(grande.size.height * grande.scale == 2400)

        // Una pequeña se queda como está.
        let pequena = imagen(ancho: 800, alto: 1200)
        #expect(ImportadorDeTickets.reducida(pequena) === pequena)

        // Varias páginas unidas: cada una reducida antes de unirlas.
        let paginas = [imagen(ancho: 3200, alto: 4000), imagen(ancho: 3200, alto: 2000)].map { ImportadorDeTickets.reducida($0) }
        let unidas = ImportadorDeTickets.unir(paginas)
        #expect(unidas.size.width * unidas.scale == 1600)
        #expect(unidas.size.height * unidas.scale == 3000)
    }
}
