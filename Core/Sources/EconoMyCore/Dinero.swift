import Foundation

/// Utilidades para importes en euros. En EconoMy los importes son siempre `Decimal`.
public enum Dinero {

    /// Redondea a céntimos. En caso de empate se aleja de cero, como hacen los bancos
    /// (1,005 → 1,01).
    public static func redondear(_ importe: Decimal) -> Decimal {
        var entrada = importe
        var resultado = Decimal()
        NSDecimalRound(&resultado, &entrada, 2, .plain)
        return resultado
    }

    /// Formatea un importe en euros en español de España ("1234,56 €", "12.345,67 €").
    public static func formatear(_ importe: Decimal) -> String {
        redondear(importe).formatted(.currency(code: "EUR").locale(Locale(identifier: "es_ES")))
    }

    // MARK: Precios por participación

    /// Decimales con los que se guarda un precio por participación: 4 de 1 € en adelante (los
    /// fondos dan así su valor liquidativo) y, por debajo, uno más por cada cifra que baja, hasta
    /// 12. Así 0,000012 € sigue siendo 0,000012 € y no se queda en 0.
    public static func decimalesDePrecio(_ precio: Decimal) -> Int {
        var valor = abs(precio)
        var decimales = 4
        while valor > 0 && valor < 1 && decimales < 12 {
            valor *= 10
            decimales += 1
        }
        return decimales
    }

    /// Un precio por participación con los decimales que le tocan (`decimalesDePrecio`).
    public static func redondearPrecio(_ precio: Decimal) -> Decimal {
        var entrada = precio
        var resultado = Decimal()
        NSDecimalRound(&resultado, &entrada, decimalesDePrecio(precio), .plain)
        return resultado
    }

    /// Un precio por participación en euros, con dos decimales o los que hagan falta para no
    /// perder cifras: "125,82 €", "63,2753 €", "0,000012 €".
    public static func formatearPrecio(_ precio: Decimal) -> String {
        let decimales = decimalesDePrecio(precio)
        return redondearPrecio(precio).formatted(
            .currency(code: "EUR").precision(.fractionLength(2...decimales)).locale(Locale(identifier: "es_ES")))
    }
}
