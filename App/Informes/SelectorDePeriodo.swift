import EconoMyCore
import SwiftUI

/// Mes, 3 meses, año o 12 meses, y las flechas para ir hacia atrás y volver.
struct SelectorDePeriodo: View {
    @Binding var tipo: TipoPeriodo
    @Binding var desplazamiento: Int
    let rango: RangoDeMeses

    var body: some View {
        VStack(spacing: 12) {
            Picker("Periodo", selection: $tipo) {
                ForEach(TipoPeriodo.allCases) { tipo in
                    Text(tipo.nombre).tag(tipo)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: tipo) { desplazamiento = 0 }

            FlechasDePeriodo(
                titulo: Formato.rango(rango), unidad: "Periodo", haySiguiente: rango.fin < Mes(contiene: .now),
                anterior: { desplazamiento -= 1 }, siguiente: { desplazamiento += 1 })
        }
    }
}
