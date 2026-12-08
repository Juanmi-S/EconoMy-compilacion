import SwiftUI
import VisionKit

/// Escáner de documentos de iOS: encuadra el ticket, lo recorta y lo endereza.
/// Un ticket largo se puede escanear en varias páginas.
struct EscanerDeDocumentos: UIViewControllerRepresentable {
    let alTerminar: @MainActor ([UIImage]) -> Void

    static var disponible: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controlador = VNDocumentCameraViewController()
        controlador.delegate = context.coordinator
        return controlador
    }

    func updateUIViewController(_ controlador: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinador {
        Coordinador(alTerminar: alTerminar)
    }

    // El escáner llama al delegado en el hilo principal: conformidad aislada al actor principal.
    @MainActor
    final class Coordinador: NSObject, @MainActor VNDocumentCameraViewControllerDelegate {
        let alTerminar: @MainActor ([UIImage]) -> Void

        init(alTerminar: @escaping @MainActor ([UIImage]) -> Void) {
            self.alTerminar = alTerminar
        }

        func documentCameraViewController(_ controlador: VNDocumentCameraViewController, didFinishWith escaneo: VNDocumentCameraScan) {
            alTerminar((0..<escaneo.pageCount).map { escaneo.imageOfPage(at: $0) })
        }

        func documentCameraViewControllerDidCancel(_ controlador: VNDocumentCameraViewController) {
            alTerminar([])
        }

        func documentCameraViewController(_ controlador: VNDocumentCameraViewController, didFailWithError error: Error) {
            alTerminar([])
        }
    }
}
