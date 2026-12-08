import Charts
import EconoMyCore
import SwiftUI

/// Barra horizontal fina proporcional a `fraccion` (0...1), con marca opcional de objetivo.
struct BarraProporcion: View {
    let fraccion: Double
    var objetivo: Double?

    var body: some View {
        GeometryReader { geometria in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.15))
                Capsule()
                    .fill(.tint)
                    .frame(width: max(4, geometria.size.width * min(max(fraccion, 0), 1)))
                if let objetivo {
                    Rectangle()
                        .fill(Color.primary)
                        .frame(width: 2, height: 12)
                        .offset(x: geometria.size.width * objetivo - 1)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12)
    }
}
