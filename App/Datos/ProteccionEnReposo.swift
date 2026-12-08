import Foundation

/// La protección de cada archivo de la app mientras el iPhone está bloqueado. Antes no se
/// pedía ninguna y todo quedaba en la que iOS da por defecto; ahora cada cosa pide la suya:
///
/// - La base de datos, su copia de antes de migrar y el registro de diagnóstico: disponibles
///   desde el primer desbloqueo tras encender el iPhone. No pueden pedir más, porque el Atajo
///   de Apple Pay abre la app y apunta el pago con el iPhone bloqueado.
/// - Los PDF y las fotos de los tickets y la red de «Restaurar»: protección completa. Con el
///   iPhone bloqueado no se pueden leer, y nada los necesita entonces.
enum ProteccionEnReposo {

    struct Regla: Equatable, Sendable {
        let url: URL
        let clase: FileProtectionType
        /// `true` si la regla vale también para todo lo que hay dentro de la carpeta.
        var conLoDeDentro = false
    }

    /// La carpeta donde SwiftData guarda, fuera de la base de datos, los archivos grandes: el
    /// PDF o la foto de cada ticket.
    static func carpetaDeOriginales(almacen: URL) -> URL {
        let nombre = almacen.deletingPathExtension().lastPathComponent
        return almacen.deletingLastPathComponent()
            .appending(path: ".\(nombre)_SUPPORT", directoryHint: .isDirectory)
            .appending(path: "_EXTERNAL_DATA", directoryHint: .isDirectory)
    }

    /// Qué protección pide la app para cada archivo suyo. Una carpeta le da la suya a lo que
    /// se cree dentro después.
    static func reglas(
        almacen: URL = Almacen.archivo,
        copiaDelEsquema: URL = Almacen.carpetaDeCopiasDelEsquema,
        diagnostico: URL = Diagnostico.archivoPorDefecto,
        red: URL = CopiaAutomatica.carpeta
    ) -> [Regla] {
        let trasElPrimerDesbloqueo = FileProtectionType.completeUntilFirstUserAuthentication
        // La carpeta de la base de datos, sin lo de dentro: SQLite crea y borra a su lado los
        // archivos -wal y -shm, que heredan la protección de la carpeta.
        var reglas = [Regla(url: almacen.deletingLastPathComponent(), clase: trasElPrimerDesbloqueo)]
        reglas += ["", "-wal", "-shm"].map {
            Regla(url: URL(fileURLWithPath: almacen.path + $0), clase: trasElPrimerDesbloqueo)
        }
        reglas += [
            Regla(url: copiaDelEsquema, clase: trasElPrimerDesbloqueo, conLoDeDentro: true),
            Regla(url: diagnostico.deletingLastPathComponent(), clase: trasElPrimerDesbloqueo, conLoDeDentro: true),
            Regla(url: carpetaDeOriginales(almacen: almacen), clase: .complete, conLoDeDentro: true),
            Regla(url: red, clase: .complete, conLoDeDentro: true),
            Regla(url: CopiaAutomatica.enPreparacion(red), clase: .complete, conLoDeDentro: true),
        ]
        return reglas
    }

    /// Lo que la app le pide al sistema de archivos. Las pruebas ponen uno que apunta lo que
    /// se le pide: el simulador no aplica la protección.
    struct Sistema: Sendable {
        var leer: @Sendable (URL) -> FileProtectionType?
        var poner: @Sendable (FileProtectionType, URL) throws -> Void

        static let real = Sistema(
            leer: { url in
                let atributos = try? FileManager.default.attributesOfItem(atPath: url.path)
                return atributos?[.protectionKey] as? FileProtectionType
            },
            poner: { clase, url in
                try FileManager.default.setAttributes([.protectionKey: clase], ofItemAtPath: url.path)
            })
    }

    /// Cada archivo o carpeta que existe ahora y la protección que le toca, en el orden de las
    /// reglas.
    static func pedidas(_ reglas: [Regla]) -> [(url: URL, clase: FileProtectionType)] {
        let gestor = FileManager.default
        var pedidas: [(url: URL, clase: FileProtectionType)] = []
        for regla in reglas where gestor.fileExists(atPath: regla.url.path) {
            pedidas.append((regla.url, regla.clase))
            guard regla.conLoDeDentro,
                  let dentro = gestor.enumerator(at: regla.url, includingPropertiesForKeys: nil) else { continue }
            for caso in dentro {
                if let url = caso as? URL { pedidas.append((url, regla.clase)) }
            }
        }
        return pedidas
    }

    struct Resultado: Equatable, Sendable {
        /// A los que se les ha cambiado la protección.
        var cambiados: [URL] = []
        /// Los que no se han podido proteger.
        var fallidos: [URL] = []
    }

    /// Pide la protección de cada regla para lo que ya exista y no la tenga. Con el iPhone
    /// bloqueado no se puede subir la protección de un archivo: lo que falle se apunta en el
    /// registro (solo cuántos) y se reintenta la próxima vez.
    @discardableResult
    static func aplicar(
        _ reglas: [Regla] = ProteccionEnReposo.reglas(), sistema: Sistema = .real,
        registro: Diagnostico = .compartido
    ) -> Resultado {
        var resultado = Resultado()
        for (url, clase) in pedidas(reglas) where sistema.leer(url) != clase {
            do {
                try sistema.poner(clase, url)
                resultado.cambiados.append(url)
            } catch {
                resultado.fallidos.append(url)
            }
        }
        if !resultado.fallidos.isEmpty {
            registro.error(.proteger, SinProteger(archivos: resultado.fallidos.count))
        }
        return resultado
    }

    /// La de la app, sin entretener a la pantalla. En las capturas y las pruebas no hay
    /// archivos que proteger.
    static func aplicarEnSegundoPlano(modo: ModoArranque = .actual) {
        guard !modo.enMemoria else { return }
        Task.detached(priority: .utility) {
            _ = aplicar()
        }
    }

    /// Lo que queda en el registro si algo no se ha podido proteger: cuántos archivos.
    struct SinProteger: Error, Equatable, CustomNSError {
        let archivos: Int

        static var errorDomain: String { "EconoMy.ProteccionEnReposo" }
        var errorCode: Int { archivos }
    }
}
