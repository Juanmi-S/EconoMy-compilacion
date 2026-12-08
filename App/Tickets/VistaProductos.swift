import EconoMyCore
import PDFKit
import SwiftUI

/// Todos los productos comprados, con búsqueda (se llega desde Informes).
struct VistaProductos: View {
    let productos: [ResumenProducto]
    let titulo: String
    @State private var busqueda = ""

    var body: some View {
        let buscado = Busqueda.Palabras(busqueda)
        let filtrados = buscado.vacias ? productos : productos.filter { buscado.estan(en: $0.nombre) }

        List(filtrados) { producto in
            FilaResumenProducto(producto: producto)
        }
        .overlay {
            if filtrados.isEmpty {
                ContentUnavailableView.search(text: busqueda)
            }
        }
        .searchable(text: $busqueda, prompt: "Buscar producto")
        .navigationTitle(titulo)
        .tituloDePantalla()
    }
}
