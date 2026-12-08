import Foundation

/// Cómo arranca la app. Todos los modos menos el normal existen solo en compilaciones de
/// depuración: la que se instala en el iPhone no tiene forma de saltarse el bloqueo ni de
/// cargar datos de ejemplo.
enum ModoArranque: Equatable, Sendable {
    case normal
    /// Muestra directamente una pantalla, con datos de ejemplo en memoria y sin Face ID:
    /// la compilación en la nube lo usa para fotografiar cada pantalla.
    case capturas(String)
    /// Pruebas de interfaz: la app completa, con datos de ejemplo en memoria y un
    /// autenticador falso en lugar de Face ID.
    case pruebas
    /// La app hace de anfitrión de las pruebas unitarias: no abre la base de datos real ni
    /// lanza ningún trabajo.
    case anfitrion

    var esCapturas: Bool {
        if case .capturas = self { true } else { false }
    }

    /// `true` si la app trabaja con una base de datos en memoria y no toca los datos reales.
    var enMemoria: Bool { self != .normal }

    /// `true` si arranca con los datos de ejemplo cargados. Una prueba que empieza por la
    /// configuración inicial arranca vacía, como la app recién instalada: lo que se ve al
    /// terminar es solo lo que se ha configurado.
    func conDatosDeEjemplo(configurada: Bool) -> Bool {
        esCapturas || (self == .pruebas && configurada)
    }

    static let actual: ModoArranque = {
        #if DEBUG
        let proceso = ProcessInfo.processInfo
        let argumentos = proceso.arguments
        if let indice = argumentos.firstIndex(of: "-capturas"), indice + 1 < argumentos.count {
            return .capturas(argumentos[indice + 1])
        }
        if argumentos.contains("-pruebas") {
            return .pruebas
        }
        if proceso.environment["XCTestConfigurationFilePath"] != nil {
            return .anfitrion
        }
        #endif
        return .normal
    }()
}

#if DEBUG
/// Deja los ajustes de la app en un estado conocido antes de cada prueba de interfaz, para
/// que ninguna dependa de lo que dejó la anterior. Argumentos de arranque:
/// `-configuracionDePrueba no` (empezar por la configuración inicial) y `-bloqueoDePrueba si`.
enum AjustesDePrueba {
    static func aplicar() {
        let ajustes = UserDefaults.standard
        if let dominio = Bundle.main.bundleIdentifier {
            ajustes.removePersistentDomain(forName: dominio)
        }
        ajustes.set(ajustes.string(forKey: "configuracionDePrueba") != "no", forKey: "configuracionCompletada")
        ajustes.set(ajustes.string(forKey: "bloqueoDePrueba") == "si", forKey: "bloqueoActivado")
    }
}
#endif
