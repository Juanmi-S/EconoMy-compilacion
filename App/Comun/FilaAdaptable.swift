import SwiftUI

/// Una fila con algo a la izquierda (el icono y los nombres) y una cifra a la derecha. Con
/// letra de accesibilidad (DESIGN.md), la cifra baja a su propia línea y los nombres ocupan
/// las líneas que necesiten: nada se corta. La cifra nunca se parte: si falta sitio, lo que
/// se acorta es el nombre.
///
/// Salió de `FilaMovimiento`, que era la única fila que lo hacía; ahora lo hacen todas.
struct FilaAdaptable<Principal: View, Cifra: View>: View {
    /// Lo que separa el contenido de la cifra cuando van en la misma línea.
    var espacio: CGFloat = 12
    @ViewBuilder let principal: () -> Principal
    @ViewBuilder let cifra: () -> Cifra

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        let grande = tamanoLetra.isAccessibilitySize
        let disposicion = grande
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: espacio))

        disposicion {
            principal()
                // Sin Spacer: dentro de AnyLayout no sabe en qué dirección crecer.
                .frame(maxWidth: grande ? nil : .infinity, alignment: .leading)
            cifra()
                .fixedSize()
                .layoutPriority(1)
        }
    }
}

extension View {
    /// Una sola línea con la letra normal; con letra de accesibilidad, las que hagan falta.
    /// Para los nombres de las filas: se acortan con «…» solo cuando hay sitio para leerlos.
    func unaLineaSalvoConLetraGrande() -> some View {
        modifier(UnaLineaSalvoConLetraGrande())
    }

    /// Hasta dos líneas con la letra normal; con letra de accesibilidad, las que hagan falta.
    func dosLineasSalvoConLetraGrande() -> some View {
        modifier(DosLineasSalvoConLetraGrande())
    }
}

private struct DosLineasSalvoConLetraGrande: ViewModifier {
    @Environment(\.dynamicTypeSize) private var tamanoLetra

    func body(content: Content) -> some View {
        content.lineLimit(tamanoLetra.isAccessibilitySize ? nil : 2)
    }
}

private struct UnaLineaSalvoConLetraGrande: ViewModifier {
    @Environment(\.dynamicTypeSize) private var tamanoLetra

    func body(content: Content) -> some View {
        content.lineLimit(tamanoLetra.isAccessibilitySize ? nil : 1)
    }
}

/// Un texto con su icono a la izquierda, como `Label`; con letra de accesibilidad se queda solo
/// el texto, que ocupa todo el ancho y las líneas que necesite. El icono, con esa letra, le
/// quita al texto casi la mitad de la línea y las palabras largas («transacciones») se cortan.
/// Solo para filas cuyo texto ya dice lo que dice el icono.
///
/// Es siempre la misma vista (un `Label` con su estilo); lo que aparece o no es el icono. Una
/// vista distinta para cada tamaño de letra (un `if` con un texto en una rama y un `Label` en
/// la otra) es lo que la auditoría de accesibilidad de Xcode marca como «letra que no crece»:
/// cambia el tamaño en caliente y ya no encuentra el texto que estaba mirando. Por lo mismo,
/// los selectores no cambian de estilo con la letra.
struct EtiquetaDeFila<Titulo: View>: View {
    /// El símbolo de SF Symbols del icono.
    let simbolo: String
    /// El icono va en el color de acento, como el de un `Label` en una lista. `false` cuando
    /// la fila entera lleva su propio color (un botón destructivo en rojo, un aviso en verde):
    /// el icono no lleva estilo propio y hereda el color de la fila igual que el texto.
    var conAcento = true
    @ViewBuilder let titulo: () -> Titulo

    var body: some View {
        Label {
            titulo()
        } icon: {
            Image(systemName: simbolo)
        }
        .labelStyle(EstiloDeEtiquetaDeFila(conAcento: conAcento))
    }
}

/// El estilo de `EtiquetaDeFila`: icono y texto en fila; con letra de accesibilidad, sin icono.
private struct EstiloDeEtiquetaDeFila: LabelStyle {
    let conAcento: Bool

    func makeBody(configuration: Configuration) -> some View {
        CuerpoDeEtiquetaDeFila(configuration: configuration, conAcento: conAcento)
    }
}

private struct CuerpoDeEtiquetaDeFila: View {
    let configuration: LabelStyleConfiguration
    let conAcento: Bool

    @Environment(\.dynamicTypeSize) private var tamanoLetra
    /// El hueco del icono, igual en todas las filas para que los textos queden alineados.
    @ScaledMetric(relativeTo: .body) private var anchoDelIcono: CGFloat = 28

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            if !tamanoLetra.isAccessibilitySize {
                icono
                    .frame(width: anchoDelIcono)
                    .accessibilityHidden(true)
            }
            configuration.title
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Con acento, el icono lleva el color de acento; sin él no lleva estilo propio y hereda el de la fila.
    @ViewBuilder private var icono: some View {
        if conAcento {
            configuration.icon.foregroundStyle(.tint)
        } else {
            configuration.icon
        }
    }
}

/// Un icono pegado a su texto, para una línea dentro de una tarjeta (no para una fila de lista).
/// `EtiquetaDeFila` reserva un hueco fijo para el icono, para que los textos de las filas de una
/// lista queden en columna; esta no reserva nada: el texto empieza donde empiezan las líneas de
/// al lado, y el icono y el texto heredan el color y la letra de fuera. Con letra de accesibilidad
/// se queda solo el texto. Es siempre la misma vista de texto; lo que aparece o no es el icono.
struct EtiquetaEnLinea<Titulo: View>: View {
    /// El símbolo de SF Symbols del icono.
    let simbolo: String
    @ViewBuilder let titulo: () -> Titulo

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if !tamanoLetra.isAccessibilitySize {
                Image(systemName: simbolo)
                    .accessibilityHidden(true)
            }
            titulo()
        }
    }
}
