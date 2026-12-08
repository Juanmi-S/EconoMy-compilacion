import Foundation

/// Un número con su nombre en singular o en plural: «1 mes», «3 meses». Evita los «1 meses»
/// y «1 participaciones» que salían al escribir el plural a mano.
public enum Plural {
    /// «1 mes», «0 meses», «3 meses».
    public static func de(_ cuantos: Int, _ uno: String, _ varios: String) -> String {
        "\(cuantos) \(cuantos == 1 ? uno : varios)"
    }

    /// Para una cantidad ya escrita, que puede llevar decimales: «1 participación»,
    /// «1,5 participaciones», «0,5 participaciones». Solo «1» va en singular.
    public static func de(texto: String, _ uno: String, _ varios: String) -> String {
        "\(texto) \(texto == "1" ? uno : varios)"
    }
}

/// Buscar un texto dentro de otro como lo hace una persona: sin distinguir mayúsculas ni
/// tildes («cafeteria» encuentra «Cafetería») y con las palabras en cualquier orden.
public enum Busqueda {
    /// `true` si todas las palabras de `busqueda` aparecen en `texto`. Una búsqueda vacía
    /// lo encuentra todo.
    public static func coincide(_ texto: String, con busqueda: String) -> Bool {
        Palabras(busqueda).estan(en: texto)
    }

    /// `true` si lo buscado aparece en alguno de los textos, entre todos: «cafe desayuno»
    /// encuentra una transacción con «Cafetería Central» de comercio y «desayuno» de nota.
    public static func coincide(algunoDe textos: [String], con busqueda: String) -> Bool {
        Palabras(busqueda).estan(enAlgunoDe: textos)
    }

    /// Lo buscado, preparado una sola vez para mirarlo en miles de textos: la lista de
    /// transacciones se filtra a cada letra que se escribe.
    public struct Palabras: Equatable, Sendable {
        private let palabras: [String]

        public init(_ busqueda: String) {
            palabras = Texto.plegado(busqueda).split(separator: " ").map(String.init)
        }

        /// `true` si no se busca nada: lo encuentra todo.
        public var vacias: Bool { palabras.isEmpty }

        /// `true` si todas las palabras aparecen en `texto`.
        public func estan(en texto: String) -> Bool {
            guard !palabras.isEmpty else { return true }
            let plegado = Texto.sinTildes(texto)
            return palabras.allSatisfy { plegado.contains($0) }
        }

        /// `true` si todas las palabras aparecen entre los textos, cada una en el que sea.
        public func estan(enAlgunoDe textos: [String]) -> Bool {
            estan(en: textos.joined(separator: " "))
        }
    }
}
