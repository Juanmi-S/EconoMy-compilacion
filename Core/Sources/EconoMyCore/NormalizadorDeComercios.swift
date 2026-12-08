import Foundation

/// Limpia el nombre de un comercio tal como llega del banco o de Apple Pay
/// ("COMPRA EN MERCADONA, S.A. 4567") para mostrarlo y para aplicar reglas ("Mercadona").
public enum NormalizadorDeComercios {

    /// Prefijos de pasarelas de pago y de los extractos que no forman parte del nombre.
    private static let prefijos = [
        "COMPRA EN ", "COMPRA TARJ. ", "COMPRA TARJETA ", "COMPRA ", "PAGO EN ", "PAGO MOVIL EN ",
        "PAGO ", "SUMUP *", "SUMUP*", "SQ *", "SQ*", "PAYPAL *", "PAYPAL*", "ZTL*", "IZ *", "IZ*",
    ]

    /// Formas jurídicas que se quitan del final o del medio del nombre.
    private static let formasJuridicas: Set<String> = ["SL", "S.L", "S.L.", "SLU", "S.L.U", "S.L.U.", "SA", "S.A", "S.A."]

    /// Palabras que van en minúscula salvo al principio.
    private static let enlaces: Set<String> = ["de", "del", "la", "las", "el", "los", "y", "e", "en"]

    public static func limpiar(_ texto: String) -> String {
        var resto = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        let original = resto

        var quitado = true
        while quitado {
            quitado = false
            for prefijo in prefijos where resto.uppercased().hasPrefix(prefijo) {
                resto = String(resto.dropFirst(prefijo.count)).trimmingCharacters(in: .whitespaces)
                quitado = true
            }
        }

        // Las palabras con cifras (número de tienda, tarjeta enmascarada) se quitan, salvo
        // la primera, que suele ser parte del nombre ("100 Montaditos"), salvo que sea un número de
        // tarjeta ("5678", "****5678", "XXXX5678"): tras «COMPRA TARJ.» la primera palabra es la
        // tarjeta, y con ella dentro la misma tienda sería un comercio distinto por cada tarjeta.
        let sueltas = resto
            .replacingOccurrences(of: ",", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
        func sinCifras(quitandoLaTarjeta: Bool) -> [String] {
            sueltas.enumerated()
                .filter { indice, palabra in
                    (indice == 0 ? !(quitandoLaTarjeta && esNumeroDeTarjeta(palabra)) : !palabra.contains(where: \.isNumber))
                        && !formasJuridicas.contains(palabra.uppercased())
                        && palabra != "*" && palabra != "-"
                }
                .map(\.element)
        }
        // Si solo queda el número de tarjeta, se deja: es lo único que dice el texto.
        var palabras = sinCifras(quitandoLaTarjeta: true)
        if palabras.isEmpty { palabras = sinCifras(quitandoLaTarjeta: false) }

        guard !palabras.isEmpty else { return original }
        return palabras.enumerated()
            .map { indice, palabra in formatear(palabra, esPrimera: indice == 0) }
            .joined(separator: " ")
    }

    /// Cuatro o más cifras seguidas, o una tarjeta enmascarada («****5678», «XXXX5678»).
    private static func esNumeroDeTarjeta(_ palabra: String) -> Bool {
        palabra.wholeMatch(of: /\d{4,}|[*xX]{2,}\d{4}|\*+\d{4}/) != nil
    }

    /// Mayúscula inicial en palabras todo en mayúsculas o todo en minúsculas.
    /// Las que ya mezclan mayúsculas y minúsculas ("McDonald's", "iPhone") se respetan.
    private static func formatear(_ palabra: String, esPrimera: Bool) -> String {
        let minusculas = palabra.lowercased()
        let mezcla = palabra != minusculas && palabra != palabra.uppercased()
        if mezcla { return palabra }
        if !esPrimera && enlaces.contains(minusculas) { return minusculas }
        return minusculas.prefix(1).uppercased() + minusculas.dropFirst()
    }
}
