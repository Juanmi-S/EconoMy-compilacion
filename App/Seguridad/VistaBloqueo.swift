import SwiftUI

struct VistaBloqueo: View {
    let desbloquear: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var tamanoIcono: CGFloat = 44

    var body: some View {
        ZStack {
            Rectangle().fill(.background).ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "lock.fill")
                    .font(.system(size: tamanoIcono))
                    .accessibilityHidden(true)
                    .foregroundStyle(.tint)
                Text("EconoMy está bloqueada")
                    .font(.title3.bold())
                Button(action: desbloquear) {
                    Label("Desbloquear con Face ID", systemImage: "faceid")
                }
                .buttonStyle(.principal)
                .controlSize(.large)
            }
        }
    }
}
