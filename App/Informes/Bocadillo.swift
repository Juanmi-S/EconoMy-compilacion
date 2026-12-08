import Charts
import EconoMyCore
import SwiftUI

struct Bocadillo<Contenido: View>: View {
    let titulo: String
    let contenido: Contenido

    init(titulo: String, @ViewBuilder contenido: () -> Contenido) {
        self.titulo = titulo
        self.contenido = contenido()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titulo).fontWeight(.semibold)
            contenido
        }
        .font(.caption)
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
    }
}
