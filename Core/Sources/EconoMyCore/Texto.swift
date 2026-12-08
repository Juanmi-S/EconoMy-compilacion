import Foundation

enum Texto {
    /// Texto para comparar: sin mayúsculas, sin tildes y con los espacios normalizados.
    /// "  Café   MÍO " → "cafe mio"
    static func plegado(_ texto: String) -> String {
        sinTildes(texto)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// Sin mayúsculas ni tildes, con los espacios como estén. "Café MÍO" → "cafe mio"
    ///
    /// Casi todo lo que escribe un banco va sin tildes ni eñes: ese texto se pasa a minúsculas
    /// por el camino corto, que da lo mismo y cuesta mucho menos.
    static func sinTildes(_ texto: String) -> String {
        if texto.utf8.allSatisfy({ $0 < 0x80 }) {
            return texto.lowercased()
        }
        return texto.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
    }
}
