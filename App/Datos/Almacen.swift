import Foundation
import SwiftData

enum Almacen {
    /// La base de datos de la app. La comparten las pantallas y los intents de Atajos y Siri,
    /// que pueden ejecutarse sin que la app esté abierta.
    static var compartido: ModelContainer { apertura.contenedor }

    /// Si la base de datos no se pudo abrir, la app no se cierra de golpe: enseña un aviso y
    /// no deja apuntar nada, para no mezclar datos nuevos con un archivo que no se ha leído.
    static var falloAlAbrir: Bool { apertura.fallo != nil }

    /// Por qué no se pudo abrir, para enseñarlo en pantalla (`VistaFalloDelAlmacen`).
    static var fallo: FalloDelAlmacen? { apertura.fallo }

    private static let apertura: (contenedor: ModelContainer, fallo: FalloDelAlmacen?) = {
        do {
            // Si esta versión de la app trae un esquema distinto del de la última vez, antes de
            // abrir (y migrar) se guarda el archivo tal como está. Sin copia no se migra.
            let ajustes = UserDefaults.standard
            try copiarAntesDeMigrar(
                archivo: archivo, version: versionDelEsquema, ultimaAbierta: ajustes.string(forKey: claveEsquemaAbierto),
                en: carpetaDeCopiasDelEsquema)
            let contenedor = try abrir(enMemoria: false)
            ajustes.set(versionDelEsquema, forKey: claveEsquemaAbierto)
            return (contenedor, nil)
        } catch {
            Diagnostico.compartido.error(.abrirAlmacen, error)
            return (crearContenedor(enMemoria: true), FalloDelAlmacen(error))
        }
    }()

    // MARK: Copia antes de migrar

    private static let claveEsquemaAbierto = "esquemaAbierto"

    /// La versión del esquema de esta app: la última del plan de migración, como «1.0.0».
    static var versionDelEsquema: String {
        let version = PlanDeMigracion.schemas.last?.versionIdentifier ?? EsquemaV1.versionIdentifier
        return "\(version.major).\(version.minor).\(version.patch)"
    }

    /// Donde se guarda el archivo de datos de antes de la última migración.
    static var carpetaDeCopiasDelEsquema: URL {
        archivo.deletingLastPathComponent().appending(path: "AntesDeMigrar", directoryHint: .isDirectory)
    }

    /// Los archivos de la copia de antes de migrar, si la hay.
    static func copiaDeAntesDeMigrar(en carpeta: URL = carpetaDeCopiasDelEsquema) -> [URL] {
        let contenido = (try? FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)) ?? []
        return contenido.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Si hay un archivo de datos y la última vez se abrió con otra versión del esquema (o no
    /// se sabe con cuál), lo copia entero a `carpeta` antes de que nadie lo migre. Solo se
    /// guarda una copia: la de la última migración. Devuelve los archivos copiados.
    @discardableResult
    static func copiarAntesDeMigrar(archivo: URL, version: String, ultimaAbierta: String?, en carpeta: URL) throws -> [URL] {
        let originales = archivos(de: archivo)
        guard !originales.isEmpty, ultimaAbierta != version else { return [] }
        let gestor = FileManager.default
        if gestor.fileExists(atPath: carpeta.path) { try gestor.removeItem(at: carpeta) }
        try gestor.createDirectory(at: carpeta, withIntermediateDirectories: true)
        var copias: [URL] = []
        for original in originales {
            let copia = carpeta.appending(path: original.lastPathComponent)
            try gestor.copyItem(at: original, to: copia)
            copias.append(copia)
        }
        return copias
    }

    /// Base de datos en memoria: para las capturas de pantalla y como reserva si falla la real.
    static func crearContenedor(enMemoria: Bool) -> ModelContainer {
        do {
            return try abrir(enMemoria: enMemoria)
        } catch {
            // Solo se llega aquí si ni siquiera hay memoria para una base de datos vacía.
            fatalError("No se ha podido crear la base de datos: \(error)")
        }
    }

    /// Abre (o crea) la base de datos de un archivo concreto, con el plan de migración.
    static func abrir(en archivo: URL) throws -> ModelContainer {
        let esquema = Schema(versionedSchema: EsquemaV1.self)
        let configuracion = ModelConfiguration(schema: esquema, url: archivo, cloudKitDatabase: .none)
        return try ModelContainer(for: esquema, migrationPlan: PlanDeMigracion.self, configurations: configuracion)
    }

    /// El archivo de la base de datos de la app.
    static var archivo: URL { configuracion(enMemoria: false).url }

    /// El archivo de datos y los dos que SQLite guarda a su lado, de los que existan. Para
    /// exportarlos tal como están cuando no se pueden abrir.
    static func archivos(de archivo: URL = Almacen.archivo) -> [URL] {
        ["", "-wal", "-shm"]
            .map { URL(fileURLWithPath: archivo.path + $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    private static func configuracion(enMemoria: Bool) -> ModelConfiguration {
        ModelConfiguration(
            schema: Schema(versionedSchema: EsquemaV1.self),
            isStoredInMemoryOnly: enMemoria,
            cloudKitDatabase: .none)
    }

    private static func abrir(enMemoria: Bool) throws -> ModelContainer {
        let esquema = Schema(versionedSchema: EsquemaV1.self)
        return try ModelContainer(
            for: esquema, migrationPlan: PlanDeMigracion.self, configurations: configuracion(enMemoria: enMemoria))
    }
}

/// Por qué no se pudo abrir la base de datos: el dominio y el número de cada error, del de
/// arriba al de más abajo. No lleva ningún dato del usuario y, sin un Mac, es la única pista
/// de lo que ha pasado.
struct FalloDelAlmacen: Equatable, Sendable {
    /// «NSCocoaErrorDomain 134110», uno por error encadenado.
    let codigos: [String]

    init(_ error: any Error) {
        var codigos: [String] = []
        // El error de SwiftData solo dice su tipo: el nombre del caso está en su descripción.
        if error is SwiftDataError {
            codigos.append(String(String(describing: error).prefix(120)))
        }
        var pendiente: NSError? = error as NSError
        while let actual = pendiente, codigos.count < 6 {
            codigos.append("\(actual.domain) \(actual.code)")
            pendiente = actual.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        self.codigos = codigos
    }

    /// Lo que se enseña y se copia.
    var texto: String { codigos.joined(separator: "\n") }
}
