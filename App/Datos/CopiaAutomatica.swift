import CryptoKit
import EconoMyCore
import Foundation
import Security

/// El original de un ticket: su PDF o su foto y el texto que se leyó de él. No va en las
/// copias de seguridad, así que una restauración que borra el ticket lo perdería.
struct OriginalDeTicket: Codable, Equatable, Sendable {
    let id: UUID
    let tipoArchivo: String
    let textoOriginal: String
    let archivo: Data?

    init(id: UUID, tipoArchivo: String, textoOriginal: String, archivo: Data?) {
        self.id = id
        self.tipoArchivo = tipoArchivo
        self.textoOriginal = textoOriginal
        self.archivo = archivo
    }
}

/// La red de «Restaurar»: los datos tal como estaban justo antes de la última restauración,
/// para poder deshacerla. Solo se guarda una, cifrada con una clave que vive en el llavero de
/// este iPhone, con protección completa y fuera de la copia del iPhone.
enum CopiaAutomatica {
    /// Donde vive la de la app.
    static var carpeta: URL {
        URL.applicationSupportDirectory.appending(path: "AntesDeRestaurar", directoryHint: .isDirectory)
    }

    /// La carpeta donde se prepara la siguiente, hasta que la restauración termina bien.
    static func enPreparacion(_ carpeta: URL) -> URL {
        carpeta.deletingLastPathComponent()
            .appending(path: carpeta.lastPathComponent + "-nueva", directoryHint: .isDirectory)
    }

    private static func archivoDeLaCopia(en carpeta: URL) -> URL {
        carpeta.appending(path: "copia")
    }

    private static func archivoDelOriginal(_ id: UUID, en carpeta: URL) -> URL {
        carpeta.appending(path: "originales", directoryHint: .isDirectory).appending(path: id.uuidString)
    }

    /// Escribe la copia y los originales, cifrados, en `carpeta`, que se crea de cero. Los
    /// originales se escriben de uno en uno: no hace falta tenerlos todos en memoria.
    static func guardar(
        _ copia: CopiaDeSeguridad, originales: some Sequence<OriginalDeTicket>, en carpeta: URL, clave: SymmetricKey
    ) throws {
        let gestor = FileManager.default
        borrar(carpeta)
        try gestor.createDirectory(
            at: carpeta.appending(path: "originales", directoryHint: .isDirectory), withIntermediateDirectories: true)
        excluirDeLaCopiaDelIPhone(carpeta)
        try escribir(try copia.codificar(), en: archivoDeLaCopia(en: carpeta), clave: clave)
        for original in originales {
            let datos = try PropertyListEncoder().encode(original)
            try escribir(datos, en: archivoDelOriginal(original.id, en: carpeta), clave: clave)
        }
    }

    /// La copia guardada. Lanza un error si no hay ninguna o si no se puede descifrar.
    static func leer(de carpeta: URL, clave: SymmetricKey) throws -> CopiaDeSeguridad {
        try CopiaDeSeguridad.decodificar(try descifrar(archivoDeLaCopia(en: carpeta), clave: clave))
    }

    /// El original de un ticket, si la copia guardada lo tiene.
    static func original(de id: UUID, en carpeta: URL, clave: SymmetricKey) -> OriginalDeTicket? {
        guard let datos = try? descifrar(archivoDelOriginal(id, en: carpeta), clave: clave) else { return nil }
        return try? PropertyListDecoder().decode(OriginalDeTicket.self, from: datos)
    }

    /// Cuándo se guardó la copia; `nil` si no hay ninguna.
    static func fecha(en carpeta: URL) -> Date? {
        let valores = try? archivoDeLaCopia(en: carpeta).resourceValues(forKeys: [.contentModificationDateKey])
        return valores?.contentModificationDate
    }

    static func borrar(_ carpeta: URL) {
        try? FileManager.default.removeItem(at: carpeta)
    }

    /// La copia recién preparada pasa a ser la única.
    static func sustituir(_ carpeta: URL, por nueva: URL) throws {
        borrar(carpeta)
        try FileManager.default.moveItem(at: nueva, to: carpeta)
        excluirDeLaCopiaDelIPhone(carpeta)
    }

    /// Las copias automáticas de versiones anteriores de la app iban sin cifrar a Documentos y
    /// se acumulaban sin límite. Ya no se usan: se borran.
    static func borrarLasAntiguas(en documentos: URL = .documentsDirectory) {
        borrar(documentos.appending(path: "CopiasAutomaticas", directoryHint: .isDirectory))
    }

    /// Lo mismo, al arrancar y sin entretener a la pantalla: quien actualiza no tiene por qué
    /// abrir «Copia de seguridad» para que se borren. En las capturas y las pruebas no hay nada.
    static func borrarLasAntiguasEnSegundoPlano(modo: ModoArranque = .actual, en documentos: URL = .documentsDirectory) {
        guard !modo.enMemoria else { return }
        Task.detached(priority: .utility) {
            borrarLasAntiguas(en: documentos)
        }
    }

    // MARK: Archivos

    private static func escribir(_ datos: Data, en url: URL, clave: SymmetricKey) throws {
        guard let cifrado = try AES.GCM.seal(datos, using: clave).combined else { throw Fallo.sinCifrar }
        try cifrado.write(to: url, options: [.atomic, .completeFileProtection])
    }

    private static func descifrar(_ url: URL, clave: SymmetricKey) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: try Data(contentsOf: url)), using: clave)
    }

    private static func excluirDeLaCopiaDelIPhone(_ carpeta: URL) {
        var valores = URLResourceValues()
        valores.isExcludedFromBackup = true
        var url = carpeta
        try? url.setResourceValues(valores)
    }

    enum Fallo: Error {
        case sinCifrar
    }
}

/// La clave de la copia automática: 256 bits al azar que se crean la primera vez y se guardan
/// en el llavero, solo en este iPhone y solo legibles con el iPhone desbloqueado.
enum LlaveroDeCopias {
    private static let servicio = "economy.copia-automatica"
    private static let cuenta = "clave"

    static func clave() throws -> SymmetricKey {
        let consulta: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicio,
            kSecAttrAccount as String: cuenta,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var encontrado: CFTypeRef?
        let estado = SecItemCopyMatching(consulta as CFDictionary, &encontrado)
        if estado == errSecSuccess, let datos = encontrado as? Data, datos.count == 32 {
            return SymmetricKey(data: datos)
        }
        guard estado == errSecSuccess || estado == errSecItemNotFound else { throw Fallo(estado: estado) }

        let nueva = SymmetricKey(size: .bits256)
        let datos = nueva.withUnsafeBytes { Data($0) }
        // Si había una entrada que no vale (otro tamaño), se sustituye.
        let entrada: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicio,
            kSecAttrAccount as String: cuenta,
        ]
        SecItemDelete(entrada as CFDictionary)
        var alta = entrada
        alta[kSecValueData as String] = datos
        alta[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let estadoDelAlta = SecItemAdd(alta as CFDictionary, nil)
        guard estadoDelAlta == errSecSuccess else { throw Fallo(estado: estadoDelAlta) }
        return nueva
    }

    /// El llavero no ha dejado leer o guardar la clave. Su número es el del sistema, que es lo
    /// que queda en el registro de diagnóstico.
    struct Fallo: Error, Equatable, CustomNSError {
        let estado: OSStatus

        static var errorDomain: String { "EconoMy.Llavero" }
        var errorCode: Int { Int(estado) }
    }
}
