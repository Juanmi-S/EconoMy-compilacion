import Foundation

/// Los archivos de «Abrir en EconoMy». iOS deja una copia de cada uno dentro de la app, y
/// antes nadie la borraba: los tickets (con lo que compras y dónde) se iban acumulando. Ahora
/// la copia se borra en cuanto se ha leído, y lo que quede se barre al pasar la app al fondo.
enum BuzonDeEntrada {
    /// Las carpetas donde iOS deja esas copias.
    static var carpetas: [URL] {
        var carpetas = [URL.documentsDirectory.appending(path: "Inbox", directoryHint: .isDirectory)]
        if let identificador = Bundle.main.bundleIdentifier {
            carpetas.append(
                URL.temporaryDirectory.appending(path: "\(identificador)-Inbox", directoryHint: .isDirectory))
        }
        return carpetas
    }

    /// `true` si el archivo es una de esas copias. Un archivo elegido en Archivos es el
    /// original del usuario: no está aquí y no se toca nunca.
    static func contiene(_ url: URL, carpetas: [URL] = BuzonDeEntrada.carpetas) -> Bool {
        let ruta = url.standardizedFileURL.resolvingSymlinksInPath().path
        return carpetas.contains { carpeta in
            let base = carpeta.standardizedFileURL.resolvingSymlinksInPath().path
            return ruta.hasPrefix(base.hasSuffix("/") ? base : base + "/")
        }
    }

    /// Borra la copia. Devuelve `false` si el archivo no es del buzón o no se ha podido borrar.
    @discardableResult
    static func borrar(_ url: URL, carpetas: [URL] = BuzonDeEntrada.carpetas) -> Bool {
        guard contiene(url, carpetas: carpetas) else { return false }
        return (try? FileManager.default.removeItem(at: url)) != nil
    }

    /// Borra todo lo que quede en el buzón. Devuelve cuántos archivos ha borrado.
    @discardableResult
    static func vaciar(carpetas: [URL] = BuzonDeEntrada.carpetas) -> Int {
        let gestor = FileManager.default
        var borrados = 0
        for carpeta in carpetas {
            let dentro = (try? gestor.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)) ?? []
            for url in dentro where (try? gestor.removeItem(at: url)) != nil {
                borrados += 1
            }
        }
        return borrados
    }

    /// Lee el archivo que acaba de llegar y borra su copia, haya ido bien o mal: el ticket
    /// queda en memoria hasta que se importa o se cancela.
    static func recibir(
        _ url: URL, carpetas: [URL] = BuzonDeEntrada.carpetas, tamanoMaximo: Int = FuenteTicket.tamanoMaximo
    ) async throws -> FuenteTicket {
        defer { borrar(url, carpetas: carpetas) }
        return try await FuenteTicket.leer(url, tamanoMaximo: tamanoMaximo)
    }

    /// El barrido de la app, sin entretener a la pantalla.
    static func vaciarEnSegundoPlano() {
        Task.detached(priority: .utility) {
            _ = vaciar()
        }
    }
}
