import Charts
import EconoMyCore
import SwiftUI

/// Eje vertical con importes abreviados y rejilla discreta.
func ejeDinero() -> some AxisContent {
    AxisMarks(position: .leading) { valor in
        AxisGridLine()
        AxisValueLabel {
            if let numero = valor.as(Double.self) {
                Text(Formato.dineroCorto(numero))
            }
        }
    }
}
