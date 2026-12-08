import Charts
import EconoMyCore
import SwiftUI

struct LineaBocadillo: View {
    let color: Color?
    let nombre: String
    let valor: Decimal

    var body: some View {
        HStack(spacing: 6) {
            if let color {
                Circle().fill(color).frame(width: 7, height: 7)
            }
            Text(nombre)
            Spacer(minLength: 12)
            Text(Formato.dinero(valor)).monospacedDigit()
        }
    }
}
