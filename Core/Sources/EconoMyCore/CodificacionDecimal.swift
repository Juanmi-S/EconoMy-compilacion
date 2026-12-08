import Foundation

// Los importes se guardan en JSON como texto ("12.50") y no como número, porque
// algunas versiones de JSONDecoder pasan los números por Double y pierden exactitud
// (3.133 podría volver como 3.1329999999999997).

extension KeyedEncodingContainer {
    mutating func codificar(importe: Decimal, clave: Key) throws {
        try encode(importe.description, forKey: clave)
    }
}

extension KeyedDecodingContainer {
    func decodificarImporte(clave: Key) throws -> Decimal {
        let texto = try decode(String.self, forKey: clave)
        guard let valor = Decimal(string: texto, locale: Locale(identifier: "en_US_POSIX")) else {
            throw DecodingError.dataCorruptedError(
                forKey: clave, in: self, debugDescription: "Importe no válido: \(texto)")
        }
        return valor
    }
}
