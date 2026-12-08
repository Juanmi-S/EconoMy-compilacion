import EconoMyCore
import SwiftData
import SwiftUI

/// El reparto objetivo por tipo de activo, guardado en el iPhone: "etf=0.9;cripto=0.1".
enum RepartoObjetivo {
    static let clave = "repartoObjetivo"

    static func leer(_ texto: String) -> [TipoActivo: Decimal] {
        var resultado: [TipoActivo: Decimal] = [:]
        for parte in texto.split(separator: ";") {
            let campos = parte.split(separator: "=")
            guard campos.count == 2, let tipo = TipoActivo(rawValue: String(campos[0])),
                  let valor = Decimal(string: String(campos[1]), locale: Locale(identifier: "en_US_POSIX")), valor > 0
            else { continue }
            resultado[tipo] = valor
        }
        return resultado
    }

    static func escribir(_ reparto: [TipoActivo: Decimal]) -> String {
        TipoActivo.allCases.compactMap { tipo in
            reparto[tipo].map { "\(tipo.rawValue)=\(NSDecimalNumber(decimal: $0).stringValue)" }
        }
        .joined(separator: ";")
    }
}
