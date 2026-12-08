import EconoMyCore
import SwiftUI

/// El color de acento que elige el usuario en Ajustes → Apariencia, pintado. Los tonos están
/// en el núcleo (`ColorAcento.tonos`), donde las pruebas comprueban su contraste.
/// Se guarda en UserDefaults con la clave `ColorAcento.clave`.
extension ColorAcento {
    static let clave = "colorAcento"

    /// El acento como tinte: símbolos, enlaces, interruptores, la pestaña activa, las gráficas.
    var color: Color {
        // El verde de marca es más oscuro con «Aumentar contraste» (DESIGN.md).
        self == .verde ? Estilo.marca : Color(claro: tonos.tinteClaro, oscuro: tonos.tinteOscuro)
    }

    /// El fondo de un botón relleno, que lleva texto encima.
    var relleno: Color {
        Color(claro: tonos.rellenoClaro, oscuro: tonos.rellenoOscuro)
    }

    /// El texto sobre el relleno: blanco en claro y negro en oscuro. Con cualquier acento da
    /// al menos 4,5:1 (lo comprueba `ColorAcentoTests`, en el núcleo).
    static let textoSobreRelleno = Color(claro: TonosDeAcento.textoClaro, oscuro: TonosDeAcento.textoOscuro)
}

/// El botón principal de una pantalla: relleno con el acento, con un texto que se lee sobre él
/// en claro y en oscuro. Sustituye a `.borderedProminent`, que pone siempre el texto en blanco
/// (1,5:1 sobre Ámbar o Menta en oscuro).
struct EstiloBotonPrincipal: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BotonPrincipal(configuracion: configuration)
    }
}

extension PrimitiveButtonStyle where Self == EstiloBotonPrincipal {
    /// Relleno con el acento y con texto legible encima.
    static var principal: EstiloBotonPrincipal { EstiloBotonPrincipal() }
}

private struct BotonPrincipal: View {
    let configuracion: PrimitiveButtonStyleConfiguration

    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde
    @Environment(\.isEnabled) private var activo

    var body: some View {
        Button(role: configuracion.role, action: configuracion.trigger) {
            // Apagado, el sistema lo pinta en gris: el texto, también atenuado.
            configuracion.label
                .foregroundStyle(activo ? AnyShapeStyle(ColorAcento.textoSobreRelleno) : AnyShapeStyle(.tertiary))
        }
        .buttonStyle(.borderedProminent)
        .tint(acento.relleno)
    }
}
