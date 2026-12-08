import SwiftUI

/// Oculta el contenido cuando la app no está activa (selector de apps, Face ID en curso).
/// Es opaco: un material translúcido deja adivinar lo que hay debajo.
struct VistaVelo: View {
    @ScaledMetric(relativeTo: .largeTitle) private var tamanoIcono: CGFloat = 56

    var body: some View {
        Rectangle()
            .fill(.background)
            .ignoresSafeArea()
            .overlay {
                Image(systemName: "eurosign.circle.fill")
                    .font(.system(size: tamanoIcono))
                    .accessibilityHidden(true)
                    .foregroundStyle(.tint)
            }
    }
}
