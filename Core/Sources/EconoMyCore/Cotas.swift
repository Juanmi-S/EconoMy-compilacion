import Foundation

/// Lo más grande y lo más lejano que la app acepta de fuera: archivos del banco, Atajos,
/// tickets escaneados y lo que se teclea. Por encima no es un dato raro, es un error de
/// lectura, y se rechaza en vez de guardarse.
public enum Cotas {

    /// Cien millones de euros (o de participaciones).
    public static let importeMaximo: Decimal = 100_000_000

    /// Años que puede tener una fecha.
    public static let años = 1990...2100

    /// Cifras que puede tener un número escrito antes de dejar de leerlo.
    static let cifrasMaximas = 30

    public static func admite(importe: Decimal) -> Bool {
        !importe.isNaN && abs(importe) <= importeMaximo
    }

    public static func admite(año: Int) -> Bool {
        años.contains(año)
    }

    /// Una fecha dentro de los años admitidos (en hora de Madrid).
    public static func admite(fecha: Date) -> Bool {
        fecha >= primerInstante && fecha < finDelUltimoAño
    }

    /// Las fechas admitidas como rango cerrado, para los selectores de fecha: del primer instante
    /// de 1990 al último de 2100. Sale de las mismas constantes que `admite(fecha:)`, así que lo que
    /// el selector deja elegir es justo lo que la copia de seguridad acepta al restaurar.
    public static var fechas: ClosedRange<Date> {
        let ultimo = Date(timeIntervalSinceReferenceDate: finDelUltimoAño.timeIntervalSinceReferenceDate.nextDown)
        return primerInstante...ultimo
    }

    /// La fecha más cercana dentro del rango admitido (la propia fecha si ya está dentro).
    public static func acotar(_ fecha: Date) -> Date {
        let rango = fechas
        return min(max(fecha, rango.lowerBound), rango.upperBound)
    }

    private static let primerInstante = Calendar.madrid.date(
        from: DateComponents(year: años.lowerBound, month: 1, day: 1)) ?? .distantPast
    private static let finDelUltimoAño = Calendar.madrid.date(
        from: DateComponents(year: años.upperBound + 1, month: 1, day: 1)) ?? .distantFuture

    /// Una fecha con hora bien formada y dentro de los años admitidos. `Calendar` corrige solo
    /// el 31 de febrero o las 25:00 y los convierte en otra fecha: aquí eso es una fecha mal leída.
    static func fecha(
        año: Int, mes: Int, dia: Int, hora: Int = 12, minuto: Int = 0, calendario: Calendar = .madrid
    ) -> Date? {
        guard admite(año: año), (1...12).contains(mes), (1...31).contains(dia),
              (0...23).contains(hora), (0...59).contains(minuto),
              let fecha = calendario.date(from: DateComponents(
                  year: año, month: mes, day: dia, hour: hora, minute: minuto))
        else { return nil }
        let leida = calendario.dateComponents([.year, .month, .day], from: fecha)
        guard leida.year == año, leida.month == mes, leida.day == dia else { return nil }
        return fecha
    }
}
