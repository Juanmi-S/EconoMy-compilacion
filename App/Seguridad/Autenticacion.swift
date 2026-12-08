import Foundation
import LocalAuthentication

/// Quien comprueba que el dueño del iPhone está delante. En la app es el sistema (Face ID o
/// el código); en las pruebas de interfaz, un doble que responde lo que se le pide.
protocol Autenticador: Sendable {
    func autenticar(motivo: String) async -> Bool
}

struct AutenticadorDelSistema: Autenticador {
    /// Pide Face ID, con el código del iPhone como respaldo.
    func autenticar(motivo: String) async -> Bool {
        let contexto = LAContext()
        var error: NSError?
        guard contexto.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return Self.abreSinIdentificarse(error)
        }
        do {
            return try await contexto.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: motivo)
        } catch {
            return false
        }
    }
}

extension AutenticadorDelSistema {
    /// Si el sistema no puede pedir Face ID ni código, la app solo se abre cuando el motivo
    /// es que el iPhone no tiene código: no hay con qué identificarse. Con cualquier otro
    /// error se queda cerrada.
    static func abreSinIdentificarse(_ error: NSError?) -> Bool {
        guard let error, error.domain == LAError.errorDomain else { return false }
        return error.code == LAError.Code.passcodeNotSet.rawValue
    }
}

enum Autenticacion {
    /// El autenticador de la app. Solo una compilación de depuración arrancada con
    /// `-pruebas` usa el doble; la que se instala en el iPhone usa siempre el sistema.
    static let actual: any Autenticador = {
        #if DEBUG
        if ModoArranque.actual == .pruebas {
            return AutenticadorDePrueba.desdeArgumentos()
        }
        #endif
        return AutenticadorDelSistema()
    }()

    static func autenticar(motivo: String) async -> Bool {
        await actual.autenticar(motivo: motivo)
    }
}

#if DEBUG
/// Doble para las pruebas de interfaz. Responde por orden lo que diga el argumento
/// `-autenticacionDePrueba no,si` y repite la última respuesta. Sin argumento, acepta siempre.
actor AutenticadorDePrueba: Autenticador {
    private var respuestas: [Bool]

    init(respuestas: [Bool]) {
        self.respuestas = respuestas.isEmpty ? [true] : respuestas
    }

    static func desdeArgumentos() -> AutenticadorDePrueba {
        let texto = UserDefaults.standard.string(forKey: "autenticacionDePrueba") ?? "si"
        return AutenticadorDePrueba(respuestas: texto.split(separator: ",").map { $0 == "si" })
    }

    func autenticar(motivo: String) async -> Bool {
        respuestas.count > 1 ? respuestas.removeFirst() : respuestas[0]
    }
}
#endif
