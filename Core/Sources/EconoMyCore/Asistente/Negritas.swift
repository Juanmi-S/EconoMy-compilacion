import Foundation

/// Los textos de Emy solo llevan una marca: `**` a cada lado de lo que va en negrita. No son
/// Markdown: un asterisco suelto, un guion bajo, un enlace o unas comillas invertidas en el
/// nombre de un comercio («PAYPAL *SPOTIFY», «APPLE_COM_BILL») son texto y se ven tal cual.
/// La app pinta las respuestas trozo a trozo (`Negritas.conFormato`, en la app), no como Markdown.
public enum Negritas {

    public struct Trozo: Equatable, Sendable {
        public let texto: String
        public let negrita: Bool
    }

    /// El texto partido en trozos normales y en negrita, sin las marcas. Una marca sin pareja
    /// (un nombre con `**` dentro) se queda como texto: no se pierde nada.
    public static func trozos(_ texto: String) -> [Trozo] {
        let partes = texto.components(separatedBy: "**")
        // Entre cada dos partes hay una marca. Las marcas van por parejas; si sobra una, es texto.
        let conPareja = (partes.count - 1) / 2 * 2
        var resultado: [Trozo] = []
        func añadir(_ parte: String, negrita: Bool) {
            guard !parte.isEmpty else { return }
            if let ultimo = resultado.last, ultimo.negrita == negrita {
                resultado[resultado.count - 1] = Trozo(texto: ultimo.texto + parte, negrita: negrita)
            } else {
                resultado.append(Trozo(texto: parte, negrita: negrita))
            }
        }
        for (posicion, parte) in partes.enumerated() {
            if posicion <= conPareja {
                añadir(parte, negrita: posicion % 2 == 1)
            } else {
                añadir("**" + parte, negrita: false)
            }
        }
        return resultado
    }

    /// Sin marcas: para leerlo en voz alta.
    public static func plano(_ texto: String) -> String {
        trozos(texto).map(\.texto).joined()
    }
}
