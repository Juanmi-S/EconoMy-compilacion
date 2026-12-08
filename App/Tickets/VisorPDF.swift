import EconoMyCore
import PDFKit
import SwiftUI

struct VisorPDF: UIViewRepresentable {
    let datos: Data

    func makeUIView(context: Context) -> PDFView {
        let vista = PDFView()
        vista.autoScales = true
        vista.document = PDFDocument(data: datos)
        return vista
    }

    func updateUIView(_ vista: PDFView, context: Context) {}
}
