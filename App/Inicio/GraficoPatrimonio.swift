import Charts
import EconoMyCore
import SwiftData
import SwiftUI

struct GraficoPatrimonio: View {
    let puntos: [PuntoPatrimonio]

    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde

    private var minimo: Double {
        puntos.map { Formato.doble($0.valor) }.min() ?? 0
    }

    var body: some View {
        Chart(puntos) { punto in
            AreaMark(
                x: .value("Mes", punto.fecha, unit: .month),
                yStart: .value("Base", minimo),
                yEnd: .value("Patrimonio", Formato.doble(punto.valor)))
                .foregroundStyle(.linearGradient(
                    colors: [acento.color.opacity(0.25), acento.color.opacity(0.02)],
                    startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.catmullRom)
                // El área es un adorno: VoiceOver lee la línea, que lleva el mes y la cifra.
                .accessibilityHidden(true)
            LineMark(
                x: .value("Mes", punto.fecha, unit: .month),
                y: .value("Patrimonio", Formato.doble(punto.valor)))
                .foregroundStyle(acento.color)
                .interpolationMethod(.catmullRom)
                .accessibilityLabel("Patrimonio de \(Formato.mes(Mes(contiene: punto.fecha)))")
                .accessibilityValue(Formato.dinero(punto.valor))
        }
        .chartYAxis(.hidden)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: Formato.estiloMesCorto)
            }
        }
    }
}
