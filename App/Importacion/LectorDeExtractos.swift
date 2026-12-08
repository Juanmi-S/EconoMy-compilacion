import EconoMyCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum ErrorDeArchivo: Error, Equatable {
    case demasiadoGrande
}

/// El archivo es un CSV que la app no reconoce ni recuerda: hay que decir cuál es cada columna.
struct ColumnasPorAsignar: Error {
    let archivo: ArchivoPorAsignar
}

/// Lee extractos en Norma 43 o en CSV. Todo se lee en el iPhone.
enum LectorDeExtractos {

    /// El extracto de un año ocupa unos cientos de KB. Un archivo mayor que esto no es un
    /// extracto, y leerlo entero dejaría la app parada.
    static let tamañoMaximo = 20 * 1024 * 1024

    /// Un extracto por cada cuenta del archivo: uno en CSV, uno o varios en Norma 43.
    ///
    /// La lectura del disco y el análisis van fuera del hilo de la pantalla (un archivo grande
    /// la dejaría parada). El acceso con ámbito de seguridad abarca todo el trabajo: se cierra
    /// cuando el trabajo en segundo plano ya ha terminado, no antes.
    ///
    /// `alTrabajar` se llama justo al empezar a trabajar, ya fuera del hilo principal: es la
    /// costura mínima que usan las pruebas para comprobar en qué hilo se lee.
    static func leer(_ url: URL, alTrabajar: @escaping @Sendable () -> Void = {}) async throws -> [ExtractoLeido] {
        let acceso = url.startAccessingSecurityScopedResource()
        defer { if acceso { url.stopAccessingSecurityScopedResource() } }
        return try await Task.detached(priority: .userInitiated) {
            alTrabajar()
            // Si el sistema dice el tamaño, se mira antes de cargar nada; si no, lo mira `leer(_:nombre:)`.
            if let tamaño = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, tamaño > LectorDeExtractos.tamañoMaximo {
                throw ErrorDeArchivo.demasiadoGrande
            }
            let datos = try Data(contentsOf: url)
            return try LectorDeExtractos.leer(datos, nombre: url.lastPathComponent)
        }.value
    }

    /// Si es un CSV de columnas desconocidas, se lee con las que el usuario eligió la otra vez
    /// para ese formato; si no eligió ninguna (o ya no sirven), lanza `ColumnasPorAsignar`.
    static func leer(_ datos: Data, nombre: String, ajustes: UserDefaults = .standard) throws -> [ExtractoLeido] {
        guard datos.count <= tamañoMaximo else { throw ErrorDeArchivo.demasiadoGrande }
        if pareceNorma43(datos) {
            let extractos = try Norma43.leer(datos)
            guard !extractos.isEmpty else { throw ErrorNorma43.vacio }
            return extractos.map { ExtractoLeido(extracto: $0, nombreArchivo: nombre, formato: "Norma 43") }
        }
        do {
            return [ExtractoLeido(extracto: try ExtractoCSV.leer(datos), nombreArchivo: nombre, formato: "CSV")]
        } catch ErrorExtractoCSV.columnasNoReconocidas(let cabeceras) {
            guard let texto = ExtractoCSV.texto(de: datos), let tabla = ExtractoCSV.porAsignar(texto: texto) else {
                throw ErrorExtractoCSV.columnasNoReconocidas(cabeceras: cabeceras)
            }
            var archivo = ArchivoPorAsignar(datos: datos, nombre: nombre, tabla: tabla, mapa: nil)
            if let recordado = MapasDeColumnas.mapa(para: tabla.firma, en: ajustes),
               let leido = try? leer(archivo, con: recordado) {
                return [leido]
            }
            archivo.mapa = MapasDeColumnas.mapa(para: tabla.firma, en: ajustes)
            throw ColumnasPorAsignar(archivo: archivo)
        }
    }

    /// Lee un CSV con las columnas elegidas a mano.
    static func leer(_ archivo: ArchivoPorAsignar, con mapa: MapaDeColumnas) throws -> ExtractoLeido {
        var conMapa = archivo
        conMapa.mapa = mapa
        return ExtractoLeido(
            extracto: try ExtractoCSV.leer(archivo.datos, mapa: mapa), nombreArchivo: archivo.nombre,
            formato: "CSV", porAsignar: conMapa)
    }

    /// Un fichero de Norma 43 empieza por la cabecera de cuenta, el registro «11».
    private static func pareceNorma43(_ datos: Data) -> Bool {
        let inicio = String(decoding: datos.prefix(200), as: UTF8.self)
        guard let primera = inicio.split(whereSeparator: \.isNewline).first else { return false }
        return primera.hasPrefix("11") && primera.count >= 70
    }

    static func mensaje(de error: Error) -> String {
        if error as? ErrorDeArchivo == .demasiadoGrande {
            return "El archivo ocupa más de 20 MB: no parece un extracto del banco."
        }
        if let error = error as? ErrorExtractoCSV {
            switch error {
            case .columnasNoReconocidas(let cabeceras):
                return "No se reconocen las columnas (\(cabeceras.joined(separator: ", "))). Descarga el extracto en CSV o en Norma 43 desde la web del banco."
            case .sinLineas:
                return "El archivo no tiene transacciones con fecha e importe."
            case .vacio:
                break
            }
        }
        if let error = error as? ErrorNorma43 {
            switch error {
            case .registroInvalido(let linea, let motivo):
                return "El archivo no es una Norma 43 válida: línea \(linea), \(motivo)."
            case .sinCabecera:
                return "El archivo no es una Norma 43 válida: le falta la cabecera de la cuenta."
            case .vacio:
                break
            }
        }
        return "El archivo está vacío o no se puede leer."
    }
}
