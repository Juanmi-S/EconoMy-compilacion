import EconoMyCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Un extracto leído de un archivo, listo para revisar.
struct ExtractoLeido: Sendable {
    var extracto: Extracto
    var nombreArchivo: String
    var formato: String
    /// Si es un CSV que se ha leído con columnas elegidas a mano: el archivo, para poder
    /// cambiarlas.
    var porAsignar: ArchivoPorAsignar? = nil
}

/// Un CSV cuyas columnas no reconoce la app: el archivo, sus cabeceras con una muestra y las
/// columnas que se eligieron la última vez para ese formato, si se eligieron.
struct ArchivoPorAsignar: Identifiable, Sendable {
    let id = UUID()
    let datos: Data
    let nombre: String
    let tabla: TablaPorAsignar
    var mapa: MapaDeColumnas?
}

/// Las columnas que el usuario eligió a mano para cada formato de CSV. Un formato son sus
/// cabeceras: el siguiente archivo con las mismas se lee solo.
enum MapasDeColumnas {
    static let clave = "mapasDeColumnasCSV"

    static func todos(en ajustes: UserDefaults = .standard) -> [String: MapaDeColumnas] {
        guard let datos = ajustes.data(forKey: clave) else { return [:] }
        return (try? JSONDecoder().decode([String: MapaDeColumnas].self, from: datos)) ?? [:]
    }

    static func mapa(para firma: String, en ajustes: UserDefaults = .standard) -> MapaDeColumnas? {
        todos(en: ajustes)[firma]
    }

    static func recordar(_ mapa: MapaDeColumnas, para firma: String, en ajustes: UserDefaults = .standard) {
        var todos = todos(en: ajustes)
        todos[firma] = mapa
        if let datos = try? JSONEncoder().encode(todos) { ajustes.set(datos, forKey: clave) }
    }
}
