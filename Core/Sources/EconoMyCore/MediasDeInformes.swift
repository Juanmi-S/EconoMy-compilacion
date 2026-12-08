import Foundation

/// Qué cuenta en Estadísticas para una media mensual y para «+N % que el periodo anterior».
///
/// Un mes del que solo hay datos a partir del día 6 está a medias (`MesesEnteros`): promediarlo
/// como si fuera entero, o compararlo con un periodo completo, da cifras sin sentido («+329 %»).
/// Aquí vive la regla para que la pantalla no la repita y se pueda probar sin simulador.
public enum MediasDeInformes {

    /// Los meses que valen para una media: ya terminados (anteriores a `hoy`) y no anteriores al
    /// primer mes entero. Sin ningún dato no vale ninguno.
    public static func mesesParaLaMedia(
        entre resumenes: [ResumenMes], hoy: Date, primerDato: Date?, calendario: Calendar = .madrid
    ) -> [ResumenMes] {
        guard let primerDato else { return [] }
        let mesActual = Mes(contiene: hoy, calendario: calendario)
        let primerMes = MesesEnteros.primero(conDatosDesde: primerDato, calendario: calendario)
        return resumenes.filter { $0.mes < mesActual && $0.mes >= primerMes }
    }

    /// La media mensual de un campo sobre los meses que cuentan, o `nil` si no queda ninguno.
    public static func media(
        _ campo: KeyPath<ResumenMes, Decimal>, de resumenes: [ResumenMes], hoy: Date, primerDato: Date?,
        calendario: Calendar = .madrid
    ) -> Decimal? {
        let validos = mesesParaLaMedia(entre: resumenes, hoy: hoy, primerDato: primerDato, calendario: calendario)
        guard !validos.isEmpty else { return nil }
        var total = Decimal(0)
        for resumen in validos { total += resumen[keyPath: campo] }
        return Dinero.redondear(total / Decimal(validos.count))
    }

    /// `true` si el periodo ya terminó y tanto él como el anterior son de meses enteros: ningún mes
    /// en curso ni anterior al primer mes entero. Si el periodo anterior empieza antes, o el propio
    /// periodo, la variación compararía algo incompleto.
    public static func variacionComparable(
        rango: RangoDeMeses, hoy: Date, primerDato: Date?, calendario: Calendar = .madrid
    ) -> Bool {
        guard let primerDato else { return false }
        let mesActual = Mes(contiene: hoy, calendario: calendario)
        let primerMes = MesesEnteros.primero(conDatosDesde: primerDato, calendario: calendario)
        return rango.fin < mesActual && rango.anterior.inicio >= primerMes
    }
}
