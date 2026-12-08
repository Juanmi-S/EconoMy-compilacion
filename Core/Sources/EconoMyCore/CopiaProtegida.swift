import Foundation

/// Copia de seguridad protegida con contraseña: el archivo de la copia normal, cifrado.
///
/// La clave sale de la contraseña con PBKDF2-SHA256 (600 000 vueltas y una sal aleatoria) y el
/// contenido se cifra con AES-256-GCM, que además detecta si alguien ha tocado el archivo o si
/// la contraseña no es la buena. El cifrado lo hace la app con CryptoKit; aquí está solo el
/// formato del archivo, que no guarda nada que permita sacar la contraseña.
public struct CopiaProtegida: Equatable, Sendable {
    /// Lo que identifica el archivo como copia protegida de EconoMy.
    public static let formatoEconoMy = "EconoMy-copia-protegida"
    /// Sube si cambia la forma de cifrar; una app antigua avisa en vez de fallar.
    public static let versionActual = 1
    public static let algoritmoActual = "PBKDF2-SHA256/AES-256-GCM"
    /// Las vueltas de PBKDF2 que recomienda OWASP para SHA-256.
    public static let iteracionesRecomendadas = 600_000
    /// Lo menos y lo más que se acepta al abrir una copia. Menos vueltas dejarían la contraseña
    /// casi sin protección; más (o un número que no cabe) colgarían la app o la cerrarían.
    public static let iteracionesAdmitidas = 100_000...10_000_000
    /// Tamaño de la sal en bytes.
    public static let tamanoSal = 16
    /// Una sal más larga que esto no la ha escrito la app.
    public static let tamanoMaximoSal = 64
    /// Una contraseña más corta no se acepta.
    public static let longitudMinima = 8

    public var formato: String
    public var version: Int
    public var algoritmo: String
    public var iteraciones: Int
    public var sal: Data
    /// Nonce, texto cifrado y etiqueta de AES-GCM, uno detrás de otro.
    public var cifrado: Data

    public init(iteraciones: Int = iteracionesRecomendadas, sal: Data, cifrado: Data) {
        formato = Self.formatoEconoMy
        version = Self.versionActual
        algoritmo = Self.algoritmoActual
        self.iteraciones = iteraciones
        self.sal = sal
        self.cifrado = cifrado
    }

    public func codificar() throws -> Data {
        let codificador = JSONEncoder()
        codificador.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try codificador.encode(self)
    }

    public static func decodificar(_ datos: Data) throws -> CopiaProtegida {
        guard let copia = try? JSONDecoder().decode(CopiaProtegida.self, from: datos),
              copia.formato == formatoEconoMy
        else { throw ErrorCopiaProtegida.noEsCopiaProtegida }
        guard copia.version <= versionActual, copia.algoritmo == algoritmoActual else {
            throw ErrorCopiaProtegida.versionNoCompatible(copia.version)
        }
        guard iteracionesAdmitidas.contains(copia.iteraciones),
              (tamanoSal...tamanoMaximoSal).contains(copia.sal.count), !copia.cifrado.isEmpty
        else { throw ErrorCopiaProtegida.archivoDanado }
        return copia
    }

    /// `true` si el archivo es una copia protegida (aunque sea de una versión más nueva).
    public static func esProtegida(_ datos: Data) -> Bool {
        struct Cabecera: Decodable { let formato: String }
        return (try? JSONDecoder().decode(Cabecera.self, from: datos))?.formato == formatoEconoMy
    }

    /// Lo que falta para que la contraseña valga, o `nil` si vale.
    public static func problema(contrasena: String, repetida: String) -> String? {
        if contrasena.count < longitudMinima { return "Usa al menos \(longitudMinima) caracteres." }
        if contrasena != repetida { return "Las dos contraseñas no coinciden." }
        return nil
    }
}

extension CopiaProtegida: Codable {
    private enum CodingKeys: String, CodingKey {
        case formato, version, algoritmo, iteraciones, sal, cifrado
    }
}

public enum ErrorCopiaProtegida: Error, Equatable {
    /// El archivo no es una copia protegida de EconoMy.
    case noEsCopiaProtegida
    /// Es de una versión más nueva de la app.
    case versionNoCompatible(Int)
    /// Le falta la sal o el contenido, o sus vueltas no son las de una copia de la app.
    case archivoDanado
    /// La contraseña no es la buena (o el archivo se ha modificado).
    case contrasenaIncorrecta
}
