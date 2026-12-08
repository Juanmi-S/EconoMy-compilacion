import SwiftUI

/// La leyenda de una gráfica con dos series, dibujada con `Text` normales. La de Swift Charts
/// no crece con la letra de accesibilidad ni baja de línea; esta sí: con letra normal, en una
/// fila; con letra de accesibilidad, una serie debajo de otra. VoiceOver no la lee: cada marca
/// de la gráfica ya dice a qué serie pertenece.
///
/// Las series son siempre las mismas vistas y lo que cambia es la disposición (`AnyLayout`). Con
/// `ViewThatFits` eran dos juegos de textos, y al cambiar de uno a otro con el tamaño de la
/// letra la auditoría de accesibilidad de Xcode los marcaba como «letra que no crece».
struct LeyendaDeGrafica: View {
    /// Cómo se dibuja la muestra de color junto al nombre.
    enum Forma {
        case punto, linea, lineaDiscontinua
    }

    struct Serie: Identifiable {
        let nombre: String
        let color: Color
        var forma: Forma = .punto
        var id: String { nombre }
    }

    let series: [Serie]

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        let disposicion = tamanoLetra.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 16))
        disposicion {
            ForEach(series) { MuestraYNombre(serie: $0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }
}

private struct MuestraYNombre: View {
    let serie: LeyendaDeGrafica.Serie

    @ScaledMetric(relativeTo: .footnote) private var lado: CGFloat = 10
    @ScaledMetric(relativeTo: .footnote) private var largo: CGFloat = 18

    var body: some View {
        HStack(spacing: 6) {
            muestra
            Text(serie.nombre)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var muestra: some View {
        switch serie.forma {
        case .punto:
            Circle()
                .fill(serie.color)
                .frame(width: lado, height: lado)
        case .linea:
            Capsule()
                .fill(serie.color)
                .frame(width: largo, height: 3)
        case .lineaDiscontinua:
            Path { camino in
                camino.move(to: CGPoint(x: 0, y: 1.5))
                camino.addLine(to: CGPoint(x: largo, y: 1.5))
            }
            .stroke(serie.color, style: StrokeStyle(lineWidth: 3, dash: [5, 4]))
            .frame(width: largo, height: 3)
        }
    }
}
