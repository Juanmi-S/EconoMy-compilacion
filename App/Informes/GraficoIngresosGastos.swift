import Charts
import EconoMyCore
import SwiftUI

// Componentes de la pestaña Informes. Reglas de la guía de visualización:
// un solo eje por gráfica, leyenda cuando hay dos series, marcas finas con extremos
// redondeados, cifras escritas en texto (nunca solo color) y un bocadillo al tocar.

/// Ingresos y gastos por mes, en barras agrupadas.
struct GraficoIngresosGastos: View {
    let resumenes: [ResumenMes]
    @State private var seleccion: Date?

    private struct Barra: Identifiable {
        let mes: Mes
        let serie: String
        let valor: Decimal
        var id: String { "\(mes)-\(serie)" }
    }

    private var barras: [Barra] {
        resumenes.flatMap {
            [Barra(mes: $0.mes, serie: "Ingresos", valor: $0.ingresos),
             Barra(mes: $0.mes, serie: "Gastos", valor: $0.gastos)]
        }
    }

    private var seleccionado: ResumenMes? {
        guard let seleccion else { return nil }
        let mes = Mes(contiene: seleccion)
        return resumenes.first { $0.mes == mes }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LeyendaDeGrafica(series: [
                .init(nombre: "Ingresos", color: Estilo.serieIngresos),
                .init(nombre: "Gastos", color: Estilo.serieGastos),
            ])
            grafica
        }
    }

    private var grafica: some View {
        Chart {
            ForEach(barras) { barra in
                BarMark(
                    x: .value("Mes", barra.mes.mitad, unit: .month),
                    y: .value("Importe", Formato.doble(barra.valor)))
                    .foregroundStyle(by: .value("Serie", barra.serie))
                    .position(by: .value("Serie", barra.serie))
                    .cornerRadius(4)
                    .opacity(barra.mes.esElActual ? 0.45 : 1)
                    .accessibilityLabel("\(barra.serie) de \(Formato.mes(barra.mes))")
                    .accessibilityValue(Formato.dinero(barra.valor))
            }
            if let seleccionado {
                RuleMark(x: .value("Mes", seleccionado.mes.mitad, unit: .month))
                    .foregroundStyle(Color.secondary.opacity(0.25))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        Bocadillo(titulo: Formato.mes(seleccionado.mes)) {
                            LineaBocadillo(color: Estilo.serieIngresos, nombre: "Ingresos", valor: seleccionado.ingresos)
                            LineaBocadillo(color: Estilo.serieGastos, nombre: "Gastos", valor: seleccionado.gastos)
                            LineaBocadillo(color: nil, nombre: "Ahorro", valor: seleccionado.ahorro)
                        }
                    }
            }
        }
        .chartForegroundStyleScale(domain: ["Ingresos", "Gastos"], range: [Estilo.serieIngresos, Estilo.serieGastos])
        // La leyenda va aparte, en `LeyendaDeGrafica`: la de Charts no crece con la letra.
        .chartLegend(.hidden)
        .chartXSelection(value: $seleccion)
        .chartXAxis {
            AxisMarks(values: resumenes.map(\.mes.mitad)) { _ in
                // Centrada bajo la pareja de barras, no bajo la de gastos.
                AxisValueLabel(format: Formato.estiloMesCorto, anchor: .top)
            }
        }
        .chartYAxis { ejeDinero() }
        .frame(height: 230)
    }
}
