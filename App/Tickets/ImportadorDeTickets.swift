import EconoMyCore
import Foundation
import ImageIO
import PDFKit
import UIKit
import Vision

enum ImportadorDeTickets {
    /// Un ticket largo ocupa dos o tres páginas. Con más de estas no es un ticket, y sacar su
    /// texto dejaría la app parada.
    static let maximoDePaginas = 20
    /// Las fotos de un mismo ticket en papel.
    static let maximoDeImagenes = 20
    /// El ancho, en píxeles, con el que se guarda la foto de un ticket: se lee bien y ocupa
    /// poco. El texto se reconoce antes, con la foto a tamaño completo.
    static let anchoMaximo: CGFloat = 1600

    /// Los píxeles que puede tener una foto de ticket (unos 50 millones: más que cualquier
    /// cámara de iPhone). Una imagen pequeña en bytes puede declarar miles de millones y,
    /// al decodificarla, dejar la app sin memoria.
    static let maximoDePixeles = 50_000_000

    /// Si la imagen se puede decodificar sin riesgo: se miden sus dimensiones sin decodificarla.
    /// Si no se pueden leer, devuelve `true` y el camino de siempre dice que no se lee.
    static func dimensionesAceptables(_ datos: Data, limite: Int = ImportadorDeTickets.maximoDePixeles) -> Bool {
        guard let fuente = CGImageSourceCreateWithData(datos as CFData, nil),
              let propiedades = CGImageSourceCopyPropertiesAtIndex(fuente, 0, nil) as? [CFString: Any],
              let ancho = propiedades[kCGImagePropertyPixelWidth] as? Int,
              let alto = propiedades[kCGImagePropertyPixelHeight] as? Int
        else { return true }
        return ancho <= limite && alto <= limite && ancho * alto <= limite
    }

    static func leer(_ fuente: FuenteTicket, ia: any ServicioIA) async throws -> TicketLeido {
        let (texto, archivo, tipo) = try await extraerTexto(fuente)
        guard !texto.limpio.isEmpty else { throw ErrorTicket.sinTexto }

        if let ticket = LectorDeTickets.leer(texto) {
            return TicketLeido(ticket: ticket, texto: texto, archivo: archivo, tipoArchivo: tipo, metodo: .lectorPropio)
        }
        if ia.disponible, let ticket = await conLimite(segundos: 45, operacion: .leerTicketConIA, { await ia.leerTicket(texto) }) {
            return TicketLeido(ticket: ticket, texto: texto, archivo: archivo, tipoArchivo: tipo, metodo: .inteligencia)
        }
        if let ticket = LectorDeTickets.leerBasico(texto, comercio: comercioProbable(texto)) {
            return TicketLeido(ticket: ticket, texto: texto, archivo: archivo, tipoArchivo: tipo, metodo: .basico)
        }
        throw ErrorTicket.sinTotal
    }

    /// Texto del ticket, archivo para guardar y su tipo.
    static func extraerTexto(_ fuente: FuenteTicket) async throws -> (String, Data, String) {
        switch fuente {
        case .pdf(let datos):
            guard let documento = PDFDocument(data: datos) else { throw ErrorTicket.sinTexto }
            guard documento.pageCount <= maximoDePaginas else { throw ErrorTicket.demasiadasPaginas }
            if let texto = documento.string, !texto.limpio.isEmpty {
                return (texto, datos, "pdf")
            }
            // PDF escaneado (sin texto dentro): OCR de sus primeras páginas.
            var paginas: [String] = []
            for indice in 0..<min(documento.pageCount, 5) {
                guard let pagina = documento.page(at: indice),
                      let imagen = pagina.thumbnail(of: CGSize(width: 1600, height: 2600), for: .mediaBox).cgImage
                else { continue }
                paginas.append(try await ocr(imagen, orientacion: .up))
            }
            return (paginas.joined(separator: "\n"), datos, "pdf")

        case .imagenes(let lista):
            guard lista.count <= maximoDeImagenes else { throw ErrorTicket.demasiadasImagenes }
            guard lista.allSatisfy({ dimensionesAceptables($0) }) else { throw ErrorTicket.demasiadoGrande }
            let imagenes = lista.compactMap(UIImage.init(data:))
            guard !imagenes.isEmpty else { throw ErrorTicket.sinTexto }
            var paginas: [String] = []
            for imagen in imagenes {
                guard let cg = imagen.cgImage else { continue }
                paginas.append(try await ocr(cg, orientacion: CGImagePropertyOrientation(imagen.imageOrientation)))
            }
            // Lo que se guarda va reducido: unir varias fotos a tamaño completo podía pasar
            // de cien megas en memoria.
            let archivo = unir(imagenes.map { reducida($0) }).jpegData(compressionQuality: 0.7) ?? lista[0]
            return (paginas.joined(separator: "\n"), archivo, "jpg")
        }
    }

    /// Reconocimiento de texto en el propio iPhone, en español.
    static func ocr(_ imagen: CGImage, orientacion: CGImagePropertyOrientation) async throws -> String {
        var peticion = RecognizeTextRequest()
        peticion.recognitionLevel = .accurate
        peticion.recognitionLanguages = [Locale.Language(identifier: "es-ES")]
        // Sin corrección de idioma: cambiaría cifras y abreviaturas del ticket.
        peticion.usesLanguageCorrection = false
        let observaciones = try await peticion.perform(on: imagen, orientation: orientacion)
        let fragmentos = observaciones.compactMap { observacion -> FragmentoTexto? in
            guard let texto = observacion.topCandidates(1).first?.string else { return nil }
            let caja = observacion.boundingBox.cgRect
            return FragmentoTexto(texto: texto, x: caja.minX, yCentro: caja.midY, alto: caja.height)
        }
        return ReconstructorDeLineas.texto(de: fragmentos)
    }

    /// La imagen con `anchoMaximo` píxeles de ancho como mucho, sin deformarla.
    static func reducida(_ imagen: UIImage, anchoMaximo: CGFloat = ImportadorDeTickets.anchoMaximo) -> UIImage {
        let ancho = imagen.size.width * imagen.scale
        let alto = imagen.size.height * imagen.scale
        guard ancho > anchoMaximo, ancho > 0 else { return imagen }
        let tamano = CGSize(width: anchoMaximo, height: (alto * anchoMaximo / ancho).rounded())
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        return UIGraphicsImageRenderer(size: tamano, format: formato).image { _ in
            imagen.draw(in: CGRect(origin: .zero, size: tamano))
        }
    }

    /// Une varias páginas escaneadas en una sola imagen, una debajo de otra.
    static func unir(_ imagenes: [UIImage]) -> UIImage {
        guard imagenes.count > 1 else { return imagenes[0] }
        let ancho = imagenes.map(\.size.width).max() ?? 0
        let alto = imagenes.map(\.size.height).reduce(0, +)
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: ancho, height: alto), format: formato).image { _ in
            var y: CGFloat = 0
            for imagen in imagenes {
                imagen.draw(in: CGRect(x: 0, y: y, width: imagen.size.width, height: imagen.size.height))
                y += imagen.size.height
            }
        }
    }

    /// La primera línea con letras suele ser el nombre de la tienda.
    private static func comercioProbable(_ texto: String) -> String {
        let primera = texto.components(separatedBy: .newlines).first { $0.contains(where: \.isLetter) } ?? "Ticket"
        return NormalizadorDeComercios.limpiar(primera)
    }

    /// Comercios que, sin regla, van a la categoría Supermercado.
    static let supermercados = ["mercadona", "carrefour", "lidl", "dia", "alcampo", "consum", "eroski", "aldi", "hipercor"]
}

extension CGImagePropertyOrientation {
    init(_ orientacion: UIImage.Orientation) {
        switch orientacion {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
