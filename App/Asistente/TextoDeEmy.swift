import EconoMyCore
import Foundation

extension Negritas {
    /// Un texto de Emy para pintarlo: el mismo texto, con la negrita puesta en lo que va entre
    /// `**`. No pasa por Markdown: los signos del nombre de un comercio se ven tal cual.
    static func conFormato(_ texto: String) -> AttributedString {
        var resultado = AttributedString()
        for trozo in trozos(texto) {
            var parte = AttributedString(trozo.texto)
            if trozo.negrita { parte.inlinePresentationIntent = .stronglyEmphasized }
            resultado.append(parte)
        }
        return resultado
    }
}
