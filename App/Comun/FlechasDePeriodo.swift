import SwiftUI

/// Un título entre dos flechas, para pasar de mes o de periodo. El dibujo de cada flecha es
/// pequeño, pero su área de toque mide al menos 44 × 44 pt, que es lo que piden las guías de
/// Apple para acertar con el dedo sin mirar.
struct FlechasDePeriodo: View {
    let titulo: String
    /// «Mes» o «Periodo»: para lo que dice VoiceOver («Mes anterior», «Periodo siguiente»).
    var unidad = "Mes"
    var hayAnterior = true
    var haySiguiente = true
    let anterior: () -> Void
    let siguiente: () -> Void

    /// El lado mínimo del área de toque de cada flecha.
    static let lado: CGFloat = 44

    var body: some View {
        HStack {
            flecha("chevron.left", "\(unidad) anterior", borde: .leading, activa: hayAnterior, accion: anterior)
            // El título ocupa el hueco entre las flechas y, con letra grande, baja a otra línea.
            Text(titulo)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            flecha("chevron.right", "\(unidad) siguiente", borde: .trailing, activa: haySiguiente, accion: siguiente)
        }
        .buttonStyle(.borderless)
    }

    /// El dibujo se queda en su borde, como antes; lo que crece es el área que responde al dedo.
    private func flecha(
        _ simbolo: String, _ etiqueta: String, borde: Alignment, activa: Bool, accion: @escaping () -> Void
    ) -> some View {
        Button(action: accion) {
            Image(systemName: simbolo)
                .frame(minWidth: Self.lado, minHeight: Self.lado, alignment: borde)
                .contentShape(.rect)
        }
        .disabled(!activa)
        .accessibilityLabel(etiqueta)
    }
}
