import EconoMyCore
import PDFKit
import SwiftUI

/// El PDF o la foto del ticket tal como se importó.
struct VistaOriginal: View {
    let datos: Data
    let tipo: String

    var body: some View {
        if tipo == "pdf" {
            VisorPDF(datos: datos)
        } else if let imagen = UIImage(data: datos) {
            ScrollView {
                Image(uiImage: imagen)
                    .resizable()
                    .scaledToFit()
            }
        } else {
            ContentUnavailableView("No se puede mostrar el archivo", systemImage: "doc")
        }
    }
}
