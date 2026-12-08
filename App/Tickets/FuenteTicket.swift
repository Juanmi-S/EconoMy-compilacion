import EconoMyCore
import Foundation
import PDFKit
import UIKit
import Vision

/// De dónde viene un ticket.
enum FuenteTicket: Sendable {
    /// PDF digital (Mercadona por correo, Carrefour desde su app).
    case pdf(Data)
    /// Fotos o páginas escaneadas de un ticket en papel, de arriba abajo.
    case imagenes([Data])
}

extension FuenteTicket {
    /// Un ticket en PDF ocupa unos cientos de KB y una foto, unos megas. Un archivo mayor que
    /// esto no es un ticket, y cargarlo entero dejaría la app sin memoria.
    static let tamanoMaximo = 25 * 1024 * 1024

    /// Las fotos de un ticket elegidas en el carrete, en el orden en que se eligieron. Con los
    /// mismos topes que el resto de entradas.
    static func deFotos(_ fotos: [Data], tamanoMaximo: Int = FuenteTicket.tamanoMaximo) throws -> FuenteTicket {
        guard !fotos.isEmpty else { throw ErrorTicket.ilegible }
        guard fotos.count <= ImportadorDeTickets.maximoDeImagenes else { throw ErrorTicket.demasiadasImagenes }
        guard fotos.allSatisfy({ $0.count <= tamanoMaximo }) else { throw ErrorTicket.demasiadoGrande }
        return .imagenes(fotos)
    }

    /// Un PDF o una imagen elegidos en Archivos o abiertos con «Abrir en EconoMy». El tamaño
    /// se mira antes de cargar nada, y el archivo se lee fuera del hilo de la pantalla.
    static func leer(_ url: URL, tamanoMaximo: Int = FuenteTicket.tamanoMaximo) async throws -> FuenteTicket {
        let acceso = url.startAccessingSecurityScopedResource()
        defer { if acceso { url.stopAccessingSecurityScopedResource() } }
        return try await Task.detached(priority: .userInitiated) {
            if let tamano = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, tamano > tamanoMaximo {
                throw ErrorTicket.demasiadoGrande
            }
            guard let datos = try? Data(contentsOf: url) else { throw ErrorTicket.ilegible }
            guard datos.count <= tamanoMaximo else { throw ErrorTicket.demasiadoGrande }
            return url.pathExtension.lowercased() == "pdf" ? FuenteTicket.pdf(datos) : FuenteTicket.imagenes([datos])
        }.value
    }
}
