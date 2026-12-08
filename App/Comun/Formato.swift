import EconoMyCore
import Foundation

/// Formatos de texto de la app, siempre en español de España y hora de Madrid.
enum Formato {
    static let es = Locale(identifier: "es_ES")

    static let nombresDeMeses = [
        "enero", "febrero", "marzo", "abril", "mayo", "junio",
        "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
    ]

    static func dinero(_ importe: Decimal) -> String {
        Dinero.formatear(importe)
    }

    /// El precio de una participación: "125,82 €", "63,2753 €" o "0,000012 €". Dos decimales o
    /// los que hagan falta para que un precio muy bajo no se quede en cero.
    static func precio(_ precio: Decimal) -> String {
        Dinero.formatearPrecio(precio)
    }

    /// Cifra sin símbolo para editarla en un campo de texto: "12,5". Completa, con todos sus
    /// decimales: lo que se enseña es exactamente lo que se vuelve a guardar.
    static func editable(_ importe: Decimal) -> String {
        LectorDeImportes.editable(importe)
    }

    static func porcentaje(_ fraccion: Decimal) -> String {
        fraccion.formatted(.percent.precision(.fractionLength(0)).locale(es))
    }

    /// Una fracción con un decimal y el signo delante también si es positiva: "+3,5 %", "-2,1 %", "0,0 %".
    static func porcentajeConSigno(_ fraccion: Decimal) -> String {
        let texto = fraccion.formatted(.percent.precision(.fractionLength(1)).locale(es))
        return fraccion > 0 ? "+" + texto : texto
    }

    /// Una tasa anual con un decimal: "10,9 %".
    static func porcentaje(tasa: Double) -> String {
        tasa.formatted(.percent.precision(.fractionLength(1)).locale(es))
    }

    /// Con signo delante también si es positivo: "+208,04 €".
    static func conSigno(_ importe: Decimal) -> String {
        importe > 0 ? "+" + dinero(importe) : dinero(importe)
    }

    /// Participaciones: hasta 6 decimales si es menos de una (cripto, fracciones), si no hasta 3.
    static func cantidad(_ valor: Decimal) -> String {
        valor.formatted(.number.precision(.fractionLength(0...(abs(valor) < 1 ? 6 : 3))).locale(es))
    }

    /// "Noviembre de 2026"
    static func mes(_ mes: Mes) -> String {
        mes.inicio().formatted(estilo(.dateTime.month(.wide).year())).conMayuscula
    }

    /// "noviembre"
    static func nombreMes(_ mes: Mes) -> String {
        mes.inicio().formatted(estilo(.dateTime.month(.wide)))
    }

    /// "Hoy", "Ayer", "Lunes, 30 de noviembre" o, si no es de este año, "Domingo, 30 de noviembre de 2025".
    static func dia(_ fecha: Date, hoy: Date = .now) -> String {
        let calendario = Calendar.madrid
        if calendario.isDate(fecha, inSameDayAs: hoy) { return "Hoy" }
        if let ayer = calendario.date(byAdding: .day, value: -1, to: hoy), calendario.isDate(fecha, inSameDayAs: ayer) {
            return "Ayer"
        }
        let esDeEsteAño = calendario.component(.year, from: fecha) == calendario.component(.year, from: hoy)
        let formato = esDeEsteAño
            ? estilo(.dateTime.weekday(.wide).day().month(.wide))
            : estilo(.dateTime.weekday(.wide).day().month(.wide).year())
        return fecha.formatted(formato).conMayuscula
    }

    /// Para lo que está por llegar: "Hoy", "Mañana" o "Sáb 5 dic".
    static func proximoDia(_ fecha: Date) -> String {
        let calendario = Calendar.madrid
        if calendario.isDateInToday(fecha) { return "Hoy" }
        if calendario.isDateInTomorrow(fecha) { return "Mañana" }
        return fecha.formatted(estilo(.dateTime.weekday(.abbreviated).day().month(.abbreviated))).conMayuscula
    }

    /// "martes, 1 de diciembre de 2026"
    static func diaCompleto(_ fecha: Date) -> String {
        fecha.formatted(estilo(.dateTime.weekday(.wide).day().month(.wide).year()))
    }

    /// "2026-12-01" en hora de Madrid.
    static func iso(_ fecha: Date) -> String {
        let c = Calendar.madrid.dateComponents([.year, .month, .day], from: fecha)
        let mes = (c.month ?? 1) < 10 ? "0\(c.month ?? 1)" : "\(c.month ?? 1)"
        let dia = (c.day ?? 1) < 10 ? "0\(c.day ?? 1)" : "\(c.day ?? 1)"
        return "\(c.year ?? 1970)-\(mes)-\(dia)"
    }

    /// "2026-12-01" → mediodía de ese día en Madrid; nil si el texto no es una fecha.
    static func desdeISO(_ texto: String) -> Date? {
        let partes = texto.limpio.split(separator: "-").compactMap { Int($0) }
        guard partes.count == 3 else { return nil }
        return Calendar.madrid.date(from: DateComponents(year: partes[0], month: partes[1], day: partes[2], hour: 12))
    }

    /// "4 nov"
    static func diaYMes(_ fecha: Date) -> String {
        fecha.formatted(estilo(.dateTime.day().month(.abbreviated)))
    }

    /// "1 dic 2026"
    static func fechaCorta(_ fecha: Date) -> String {
        fecha.formatted(estilo(.dateTime.day().month(.abbreviated).year()))
    }

    /// "Noviembre de 2026", "2026", "Sept – nov 2026" o "Dic 2025 – nov 2026".
    static func rango(_ rango: RangoDeMeses) -> String {
        if rango.numeroDeMeses == 1 { return mes(rango.inicio) }
        if rango.inicio.año == rango.fin.año && rango.inicio.numero == 1 && rango.fin.numero == 12 {
            return "\(rango.inicio.año)"
        }
        let conAño = estilo(.dateTime.month(.abbreviated).year())
        let inicio = rango.inicio.año == rango.fin.año
            ? rango.inicio.inicio().formatted(estilo(.dateTime.month(.abbreviated)))
            : rango.inicio.inicio().formatted(conAño)
        return "\(inicio.conMayuscula) – \(rango.fin.inicio().formatted(conAño))"
    }

    /// Para ejes de gráficas: "1,2 mil €".
    static func dineroCorto(_ valor: Double) -> String {
        "\(valor.formatted(.number.notation(.compactName).locale(es))) €"
    }

    static var estiloMesCorto: Date.FormatStyle {
        estilo(.dateTime.month(.abbreviated))
    }

    /// Para gráficas, que trabajan con Double. Nunca para cálculos.
    static func doble(_ importe: Decimal) -> Double {
        NSDecimalNumber(decimal: importe).doubleValue
    }

    private static func estilo(_ base: Date.FormatStyle) -> Date.FormatStyle {
        var estilo = base
        estilo.locale = es
        estilo.calendar = Calendar.madrid
        estilo.timeZone = Calendar.madrid.timeZone
        return estilo
    }
}
