import EconoMyCore
import SwiftData
import SwiftUI

/// Barra de lo gastado sobre el límite, en el color de acento. Llena del todo al pasarse.
struct BarraPresupuesto: View {
    let fraccion: Decimal

    var body: some View {
        ProgressView(value: min(max(Formato.doble(fraccion), 0), 1))
            .tint(.accentColor)
            .accessibilityHidden(true)
    }
}
