import Charts
import EconoMyCore
import SwiftUI

/// Gasto acumulado del mes frente al del mes anterior.
struct GraficoRitmo: View {
    let actual: [PuntoAcumulado]
    let anterior: [PuntoAcumulado]
    let nombreActual: String
    let nombreAnterior: String
    let diasDelMes: Int

    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde
    @State private var seleccion: Int?

    private var ultimoDia: Int {
        max(diasDelMes, anterior.last?.dia ?? 0, actual.last?.dia ?? 0, 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LeyendaDeGrafica(series: [
                .init(nombre: nombreActual.conMayuscula, color: acento.color, forma: .linea),
                .init(nombre: nombreAnterior.conMayuscula, color: .gray, forma: .lineaDiscontinua),
            ])
            grafica
        }
    }

    private var grafica: some View {
        Chart {
            ForEach(anterior, id: \.dia) { punto in
                LineMark(x: .value("Día", punto.dia), y: .value("Gasto", Formato.doble(punto.acumulado)))
                    .foregroundStyle(by: .value("Mes", nombreAnterior))
                    .lineStyle(by: .value("Mes", nombreAnterior))
                    .accessibilityLabel("\(nombreAnterior.conMayuscula), hasta el día \(punto.dia)")
                    .accessibilityValue(Formato.dinero(punto.acumulado))
            }
            ForEach(actual, id: \.dia) { punto in
                LineMark(x: .value("Día", punto.dia), y: .value("Gasto", Formato.doble(punto.acumulado)))
                    .foregroundStyle(by: .value("Mes", nombreActual))
                    .lineStyle(by: .value("Mes", nombreActual))
                    .accessibilityLabel("\(nombreActual.conMayuscula), hasta el día \(punto.dia)")
                    .accessibilityValue(Formato.dinero(punto.acumulado))
            }
            if let seleccion {
                RuleMark(x: .value("Día", seleccion))
                    .foregroundStyle(Color.secondary.opacity(0.25))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        Bocadillo(titulo: "Día \(seleccion)") {
                            if let punto = actual.first(where: { $0.dia == seleccion }) {
                                LineaBocadillo(color: acento.color, nombre: nombreActual.conMayuscula, valor: punto.acumulado)
                            }
                            if let punto = anterior.first(where: { $0.dia == seleccion }) {
                                LineaBocadillo(color: .gray, nombre: nombreAnterior.conMayuscula, valor: punto.acumulado)
                            }
                        }
                    }
            }
        }
        .chartForegroundStyleScale(domain: [nombreActual, nombreAnterior], range: [acento.color, Color.gray])
        // El mes anterior, discontinuo: con el acento Grafito las dos líneas son grises, y así
        // se distinguen por la forma y no solo por el color.
        .chartLineStyleScale(
            domain: [nombreActual, nombreAnterior],
            range: [StrokeStyle(lineWidth: 2), StrokeStyle(lineWidth: 2, dash: [5, 4])])
        // La leyenda va aparte, en `LeyendaDeGrafica`: la de Charts no crece con la letra.
        .chartLegend(.hidden)
        // El eje llega al último día de cualquiera de los dos meses (octubre tiene 31 y
        // noviembre 30); si no, la línea del mes más largo se sale del recuadro.
        .chartXScale(domain: 1...ultimoDia)
        .chartXAxis {
            AxisMarks(values: [1, 10, 20, ultimoDia]) { _ in
                AxisValueLabel()
            }
        }
        .chartPlotStyle { $0.clipped() }
        .chartXSelection(value: $seleccion)
        .chartYAxis { ejeDinero() }
        .frame(height: 200)
    }
}
