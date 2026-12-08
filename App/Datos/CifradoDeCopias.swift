import CommonCrypto
import CryptoKit
import EconoMyCore
import Foundation

/// Cifra y descifra las copias de seguridad con una contraseña (formato en `CopiaProtegida`).
/// No guarda la contraseña en ningún sitio: si se olvida, la copia no se puede abrir.
enum CifradoDeCopias {

    /// Cifra el archivo de una copia normal. Tarda en torno a medio segundo a propósito (PBKDF2):
    /// llámalo fuera del hilo principal.
    nonisolated static func proteger(_ copia: Data, contrasena: String) throws -> Data {
        // 16 bytes aleatorios del generador seguro del sistema.
        let sal = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        let iteraciones = CopiaProtegida.iteracionesRecomendadas
        let clave = try clave(contrasena: contrasena, sal: sal, iteraciones: iteraciones)
        guard let cifrado = try AES.GCM.seal(copia, using: clave).combined else { throw ErrorCifrado.sinCifrado }
        return try CopiaProtegida(iteraciones: iteraciones, sal: sal, cifrado: cifrado).codificar()
    }

    /// Devuelve el archivo de la copia normal. Lanza `ErrorCopiaProtegida.contrasenaIncorrecta`
    /// si la contraseña no es la buena o el archivo se ha modificado.
    nonisolated static func abrir(_ archivo: Data, contrasena: String) throws -> Data {
        let protegida = try CopiaProtegida.decodificar(archivo)
        let clave = try clave(contrasena: contrasena, sal: protegida.sal, iteraciones: protegida.iteraciones)
        do {
            return try AES.GCM.open(AES.GCM.SealedBox(combined: protegida.cifrado), using: clave)
        } catch {
            throw ErrorCopiaProtegida.contrasenaIncorrecta
        }
    }

    /// PBKDF2-SHA256. La contraseña se normaliza (NFC) para que «ñ» o «á» den la misma clave
    /// se escriban como se escriban.
    nonisolated private static func clave(contrasena: String, sal: Data, iteraciones: Int) throws -> SymmetricKey {
        let normalizada = contrasena.precomposedStringWithCanonicalMapping
        var derivada = [UInt8](repeating: 0, count: 32)
        let estado = sal.withUnsafeBytes { bytesSal in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                normalizada, normalizada.utf8.count,
                bytesSal.bindMemory(to: UInt8.self).baseAddress, sal.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iteraciones),
                &derivada, derivada.count)
        }
        guard estado == Int32(kCCSuccess) else { throw ErrorCifrado.sinClave }
        defer { derivada.withUnsafeMutableBytes { memset($0.baseAddress, 0, $0.count) } }
        return SymmetricKey(data: derivada)
    }

    enum ErrorCifrado: Error {
        case sinCifrado
        case sinClave
    }
}
