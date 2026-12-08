import Foundation

/// Convierte en un número exacto un importe escrito como texto, tal como lo
/// mandan Atajos, los extractos bancarios o el propio usuario:
/// "12,50 €", "€12.50", "1.234,56 EUR", "-3,20 €", "(4,00 €)"...
///
/// Reglas para distinguir el separador decimal del de miles:
/// - Si aparecen "," y ".", el último de los dos es el decimal ("1.234,56", "1,234.56").
/// - Si solo aparece uno y se repite, es de miles ("1.234.567").
/// - Si solo aparece una vez, es decimal salvo que lleve exactamente tres cifras
///   detrás ("1.000" son mil euros; "12,5" son doce con cincuenta).
public enum LectorDeImportes {

    /// Devuelve el importe, o `nil` si el texto no contiene ninguna cifra o la cifra pasa de
    /// lo que la app admite (`Cotas`).
    public static func decimal(desde texto: String) -> Decimal? {
        guard let (cifras, negativo) = cifrasYSigno(de: texto) else { return nil }
        return valor(de: cifras, decimal: separadorDecimal(en: cifras), negativo: negativo)
    }

    /// Lee un importe sabiendo ya cuál es el separador decimal (lo dice la columna entera de un
    /// CSV, ver `separadorDecimal(deColumna:)`). Con «,» como decimal, «1,234» es 1,234 y no
    /// 1234. Si el decimal aparece más de una vez, el texto contradice a la columna y no se lee.
    public static func decimal(desde texto: String, separadorDecimal: Character) -> Decimal? {
        guard let (cifras, negativo) = cifrasYSigno(de: texto) else { return nil }
        guard cifras.filter({ $0 == separadorDecimal }).count <= 1 else { return nil }
        return valor(de: cifras, decimal: cifras.contains(separadorDecimal) ? separadorDecimal : nil, negativo: negativo)
    }

    /// Qué separador usa como decimal una columna de importes, mirándola entera: «,», «.» o
    /// `nil` si ninguna cifra lo aclara (todas enteras o del tipo «1.000»).
    ///
    /// Aclaran: una cifra con los dos separadores (el último es el decimal), un separador
    /// repetido (es el de miles) y un separador único que no puede ser de miles porque no lleva
    /// tres cifras detrás, lleva más de tres delante o va tras un cero («12,50», «1234,567», «0,125»).
    public static func separadorDecimal(deColumna textos: [String]) -> Character? {
        var votos: [Character: Int] = [:]
        for texto in textos {
            guard let (cifras, _) = cifrasYSigno(de: texto), let ultimo = cifras.last(where: esSeparador) else { continue }
            let otro: Character = ultimo == "," ? "." : ","
            if cifras.contains(otro) {
                votos[ultimo, default: 0] += 1
            } else if cifras.filter({ $0 == ultimo }).count > 1 {
                votos[otro, default: 0] += 1
            } else {
                let trozos = cifras.split(separator: ultimo, omittingEmptySubsequences: false)
                let delante = trozos.first ?? ""
                let detras = trozos.last ?? ""
                if detras.count != 3 || delante.count > 3 || delante.isEmpty || delante == "0" {
                    votos[ultimo, default: 0] += 1
                }
            }
        }
        let coma = votos[","] ?? 0
        let punto = votos["."] ?? 0
        if coma == punto { return nil }
        return coma > punto ? "," : "."
    }

    /// Los dígitos y separadores del texto, y si es negativo: un signo menos (o un paréntesis
    /// contable) antes de la primera cifra, o un menos justo al final («2,00-», como lo escriben
    /// algunos bancos). Un menos en medio («12,50 - Bar») no cuenta.
    private static func cifrasYSigno(de texto: String) -> (cifras: String, negativo: Bool)? {
        var negativo = false
        var menosDetras = false
        var cifras = ""  // solo dígitos y separadores

        for caracter in texto {
            if esDigito(caracter) || esSeparador(caracter) {
                cifras.append(caracter)
                menosDetras = false
            } else if caracter == "-" || caracter == "\u{2212}" {
                if cifras.isEmpty { negativo = true } else { menosDetras = true }
            } else if caracter == "(" {
                if cifras.isEmpty { negativo = true }
            } else if caracter != "€", !caracter.isWhitespace {
                // Letras u otros símbolos después del menos: no era el signo del importe.
                menosDetras = false
            }
        }
        guard cifras.contains(where: esDigito) else { return nil }
        return (cifras, negativo || menosDetras)
    }

    private static func valor(de cifras: String, decimal: Character?, negativo: Bool) -> Decimal? {
        let indiceDecimal = decimal.flatMap { cifras.lastIndex(of: $0) }
        var normalizado = ""
        for indice in cifras.indices {
            let caracter = cifras[indice]
            if indice == indiceDecimal {
                normalizado.append(".")
            } else if esDigito(caracter) {
                normalizado.append(caracter)
            }
        }
        // Un número de cien cifras o de cientos de millones no es un importe: es una lectura mala.
        guard normalizado.count <= Cotas.cifrasMaximas,
              let valor = Decimal(string: normalizado, locale: Locale(identifier: "en_US_POSIX")),
              Cotas.admite(importe: valor)
        else { return nil }
        return negativo ? -valor : valor
    }

    // MARK: Lo que se teclea en la app

    /// Lee una cifra escrita en un campo de la app (importe, participaciones, precio, porcentaje).
    ///
    /// Es estricto, porque aquí un error no se ve: se guarda. A diferencia de `decimal(desde:)`,
    /// no adivina:
    /// - Un único separador, coma o punto, es siempre el decimal: «0,125» es 0,125 y nunca 125.
    /// - Con varios separadores solo vale la forma completa con miles, «1.234,56» o «1,234.56».
    /// - Cualquier otra cosa (letras, dos comas, grupos de miles mal formados) no es una cifra.
    ///
    /// Admite espacios, el símbolo del euro y un signo menos delante.
    public static func tecleado(_ texto: String) -> Decimal? {
        var negativo = false
        var cifras = ""
        for caracter in texto {
            if esDigito(caracter) || esSeparador(caracter) {
                cifras.append(caracter)
            } else if caracter == "-" || caracter == "\u{2212}" {
                guard cifras.isEmpty, !negativo else { return nil }
                negativo = true
            } else if caracter != "€", !caracter.isWhitespace {
                return nil
            }
        }
        guard cifras.contains(where: esDigito), let partes = partes(de: cifras) else { return nil }

        let entero = partes.entero.isEmpty ? "0" : partes.entero
        let normalizado = partes.decimales.isEmpty ? entero : "\(entero).\(partes.decimales)"
        guard normalizado.count <= Cotas.cifrasMaximas,
              let valor = Decimal(string: normalizado, locale: Locale(identifier: "en_US_POSIX")),
              Cotas.admite(importe: valor)
        else { return nil }
        return negativo ? -valor : valor
    }

    /// La cifra tal como se enseña en un campo para editarla: completa, con coma decimal y sin
    /// separador de miles. `tecleado(editable(x))` devuelve siempre `x`.
    public static func editable(_ valor: Decimal) -> String {
        valor.description.replacingOccurrences(of: ".", with: ",")
    }

    /// Parte entera y decimal de una cifra tecleada, o `nil` si sus separadores no tienen sentido.
    private static func partes(de cifras: String) -> (entero: String, decimales: String)? {
        let separadores = cifras.filter(esSeparador)
        guard let ultimo = separadores.last else { return (cifras, "") }

        if separadores.count == 1 {
            let trozos = cifras.split(separator: ultimo, omittingEmptySubsequences: false)
            return (String(trozos[0]), String(trozos[1]))
        }

        // Varios separadores: el de miles se repite y el decimal, si lo hay, es otro y va al final.
        let miles: Character
        var entero = cifras
        var decimales = ""
        if separadores.allSatisfy({ $0 == ultimo }) {
            miles = ultimo
        } else {
            miles = ultimo == "," ? "." : ","
            guard separadores.dropLast().allSatisfy({ $0 == miles }) else { return nil }
            let trozos = cifras.split(separator: ultimo, omittingEmptySubsequences: false)
            entero = String(trozos[0])
            decimales = String(trozos[1])
        }
        let grupos = entero.split(separator: miles, omittingEmptySubsequences: false)
        guard let primero = grupos.first, (1...3).contains(primero.count), !primero.hasPrefix("0"),
              grupos.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        return (grupos.joined(), decimales)
    }

    // MARK: Separadores

    private static func separadorDecimal(en cifras: String) -> Character? {
        guard let ultimo = cifras.last(where: esSeparador) else { return nil }
        let otro: Character = ultimo == "," ? "." : ","

        if cifras.contains(otro) { return ultimo }

        if cifras.filter({ $0 == ultimo }).count > 1 { return nil }

        let cifrasDetras = cifras.split(separator: ultimo, omittingEmptySubsequences: false).last?.count ?? 0
        return cifrasDetras == 3 ? nil : ultimo
    }

    private static func esDigito(_ caracter: Character) -> Bool {
        guard let ascii = caracter.asciiValue else { return false }
        return (48...57).contains(ascii)  // "0"..."9"
    }

    private static func esSeparador(_ caracter: Character) -> Bool {
        caracter == "," || caracter == "."
    }
}
