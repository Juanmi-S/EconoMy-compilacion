import SwiftUI

/// Una cifra en un formulario con su nombre delante, para que no lo pierda al escribir:
/// «Límite al mes       250 €».
struct CampoCifra: View {
    let titulo: String
    @Binding var texto: String
    var unidad: String? = "€"
    var marcador = "0,00"

    var body: some View {
        LabeledContent {
            HStack(spacing: 4) {
                TextField(titulo, text: $texto, prompt: Text(marcador))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                if let unidad {
                    Text(unidad)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
        } label: {
            Text(titulo)
        }
    }
}
