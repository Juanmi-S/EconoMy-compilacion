import EconoMyCore
import SwiftData
import SwiftUI

/// Barra de progreso con una raya en el objetivo.
struct BarraConObjetivo: View {
    let fraccion: Decimal
    let objetivo: Decimal?

    var body: some View {
        BarraPresupuesto(fraccion: fraccion)
            .overlay(alignment: .leading) {
                if let objetivo {
                    GeometryReader { geo in
                        Capsule()
                            .fill(.secondary)
                            .frame(width: 2, height: 12)
                            .offset(x: geo.size.width * min(max(Formato.doble(objetivo), 0), 1) - 1)
                            .frame(maxHeight: .infinity, alignment: .center)
                    }
                }
            }
    }
}
