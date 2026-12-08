import EconoMyCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// El archivo JSON que se exporta con el selector de Archivos.
struct DocumentoCopia: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var datos: Data

    init(datos: Data) {
        self.datos = datos
    }

    init(configuration: ReadConfiguration) throws {
        guard let datos = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.datos = datos
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: datos)
    }
}
