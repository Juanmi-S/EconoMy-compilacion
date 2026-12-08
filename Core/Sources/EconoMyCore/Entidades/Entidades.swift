import Foundation

/// Un banco o un bróker que se puede elegir como entidad de una cuenta.
public struct Entidad: Hashable, Sendable, Identifiable {
    public enum Clase: String, Sendable {
        case banco, broker
    }

    public let nombre: String
    public let clase: Clase
    /// Otros nombres por los que se encuentra: el del registro del Banco de España, la
    /// entidad de una marca comercial o nombres antiguos (Bankia, Liberbank...).
    public let alias: [String]
    /// De los bancos que más gente usa: salen arriba de la lista.
    public let habitual: Bool

    public var id: String { "\(clase.rawValue):\(nombre)" }
}

/// La lista de bancos de España y de brókers, ordenada y con búsqueda.
public enum Entidades {
    /// Un apartado de la lista por la inicial («A», «B»...; «#» si no empieza por letra).
    public struct Grupo: Identifiable, Sendable {
        public let letra: String
        public let entidades: [Entidad]
        public var id: String { letra }
    }

    /// Una entidad encontrada. Si se encontró por otro nombre, `porAlias` dice cuál.
    public struct Resultado: Identifiable, Sendable {
        public let entidad: Entidad
        public let porAlias: String?
        public var id: String { entidad.id }
    }

    static let registro: [Entidad] = lineas.split(separator: "\n").compactMap { linea -> Entidad? in
        let campos = linea.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard campos.count == 4, let clase = Entidad.Clase(rawValue: campos[0]), !campos[1].isEmpty else {
            return nil
        }
        let alias = campos[2].split(separator: ";")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return Entidad(nombre: campos[1], clase: clase, alias: alias, habitual: campos[3] == "h")
    }

    /// Todos los bancos, de la A a la Z.
    public static let bancos: [Entidad] = ordenadas(registro.filter { $0.clase == .banco })
    /// Los brókers, de la A a la Z.
    public static let brokers: [Entidad] = ordenadas(registro.filter { $0.clase == .broker })
    /// Los bancos que más gente usa, de la A a la Z.
    public static let habituales: [Entidad] = bancos.filter(\.habitual)
    /// Los bancos agrupados por su inicial.
    public static let porLetra: [Grupo] = {
        var grupos: [Grupo] = []
        for entidad in bancos {
            let letra = inicial(de: entidad.nombre)
            if let ultimo = grupos.last, ultimo.letra == letra {
                grupos[grupos.count - 1] = Grupo(letra: letra, entidades: ultimo.entidades + [entidad])
            } else {
                grupos.append(Grupo(letra: letra, entidades: [entidad]))
            }
        }
        return grupos
    }()

    /// Busca por el nombre o por los otros nombres, sin mirar mayúsculas ni tildes. Primero
    /// las que empiezan por lo escrito, luego las que tienen una palabra que empieza así y
    /// luego el resto. Con `incluirBrokers`, los brókers van delante.
    public static func buscar(_ texto: String, incluirBrokers: Bool = false) -> [Resultado] {
        let buscada = clave(texto)
        guard !buscada.isEmpty else { return [] }
        let lista: [Entidad] = incluirBrokers ? brokers + bancos : bancos
        var vistos = Set<String>()
        var encontrados: [(orden: Int, indice: Int, resultado: Resultado)] = []
        for (indice, entidad) in lista.enumerated() {
            let nombre = clave(entidad.nombre)
            guard !vistos.contains(nombre) else { continue }
            if let orden = parecido(nombre, buscada) {
                let resultado = Resultado(entidad: entidad, porAlias: nil)
                encontrados.append((orden: orden, indice: indice, resultado: resultado))
                vistos.insert(nombre)
            } else if let alias = entidad.alias.first(where: { clave($0).contains(buscada) }) {
                let resultado = Resultado(entidad: entidad, porAlias: alias)
                encontrados.append((orden: 3, indice: indice, resultado: resultado))
                vistos.insert(nombre)
            }
        }
        encontrados.sort { ($0.orden, $0.indice) < ($1.orden, $1.indice) }
        return encontrados.map(\.resultado)
    }

    /// La entidad de la lista con ese nombre exacto (sin mirar mayúsculas ni tildes), si la hay.
    public static func conocida(_ nombre: String) -> Entidad? {
        let buscada = clave(nombre)
        guard !buscada.isEmpty else { return nil }
        return (brokers + bancos).first { clave($0.nombre) == buscada }
    }

    /// Si dos nombres son la misma entidad aunque cambien mayúsculas, tildes o el apóstrofo.
    public static func mismaEntidad(_ uno: String, _ otro: String) -> Bool {
        let a = clave(uno)
        return !a.isEmpty && a == clave(otro)
    }

    // MARK: Ayudas

    /// El texto para comparar: en minúsculas, sin tildes, con el apóstrofo recto (el
    /// teclado del iPhone escribe ’) y sin espacios de sobra.
    static func clave(_ texto: String) -> String {
        texto.replacingOccurrences(of: "’", with: "'")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// 0 si el nombre empieza por lo buscado, 1 si alguna palabra empieza así, 2 si lo
    /// contiene en medio; nil si no lo contiene.
    static func parecido(_ nombre: String, _ buscada: String) -> Int? {
        if nombre.hasPrefix(buscada) { return 0 }
        if nombre.contains(" " + buscada) { return 1 }
        if nombre.contains(buscada) { return 2 }
        return nil
    }

    static func inicial(de nombre: String) -> String {
        guard let primera = clave(nombre).first, primera.isLetter else { return "#" }
        return String(primera).uppercased()
    }

    static func ordenadas(_ lista: [Entidad]) -> [Entidad] {
        lista.sorted { clave($0.nombre) < clave($1.nombre) }
    }
}
