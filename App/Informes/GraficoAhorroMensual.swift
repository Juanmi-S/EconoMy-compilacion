import Charts
import EconoMyCore
import SwiftUI

/// Ahorro de cada mes: hacia arriba si sobró dinero, hacia abajo si se gastó más de lo ingresado.
struct GraficoAhorroMensual: View {
    let resumenes: [ResumenMes]
    @State private var seleccion: Date?

    private var seleccionado: ResumenMes? {
        guard let seleccion else { return nil }
        let mes = Mes(contiene: seleccion)
        return resumenes.first { $0.mes == mes }
    }

    var body: some View {
        Chart {
            ForEach(resumenes, id: \.mes) { resumen in
                BarMark(
                    x: .value("Mes", resumen.mes.mitad, unit: .month),
                    y: .value("Ahorro", Formato.doble(resumen.ahorro)))
                    .foregroundStyle(resumen.ahorro >= 0 ? Estilo.serieIngresos : Estilo.negativo)
                    .cornerRadius(4)
                    .opacity(resumen.mes.esElActual ? 0.45 : 1)
                    .accessibilityLabel("Ahorro de \(Formato.mes(resumen.mes))")
                    .accessibilityValue(Formato.dinero(resumen.ahorro))
            }
            RuleMark(y: .value("Cero", 0))
                .foregroundStyle(Color.secondary.opacity(0.6))
                .lineStyle(StrokeStyle(lineWidth: 1))
            if let seleccionado {
                RuleMark(x: .value("Mes", seleccionado.mes.mitad, unit: .month))
                    .foregroundStyle(Color.secondary.opacity(0.25))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        Bocadillo(titulo: Formato.mes(seleccionado.mes)) {
                            LineaBocadillo(color: nil, nombre: "Ahorro", valor: seleccionado.ahorro)
                            if let tasa = seleccionado.tasaDeAhorro {
                                Text("Tasa de ahorro: \(Formato.porcentaje(tasa))")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
            }
        }
        .chartXSelection(value: $seleccion)
        .chartXAxis {
            AxisMarks(values: resumenes.map(\.mes.mitad)) { _ in
                AxisValueLabel(format: Formato.estiloMesCorto)
            }
        }
        .chartYAxis { ejeDinero() }
        .frame(height: 180)
    }
}
