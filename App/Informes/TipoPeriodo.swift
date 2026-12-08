import EconoMyCore
import Foundation

/// Los periodos que se pueden elegir en Estadísticas.
enum TipoPeriodo: String, CaseIterable, Identifiable {
    case mes, trimestre, anio, doceMeses

    var id: String { rawValue }

    var nombre: String {
        switch self {
        case .mes: "Mes"
        case .trimestre: "3 meses"
        case .anio: "Año"
        case .doceMeses: "12 meses"
        }
    }

    /// El periodo que toca, `desplazamiento` periodos atrás (negativo) desde hoy.
    func rango(desplazamiento: Int, hoy: Date) -> RangoDeMeses {
        let actual = Mes(contiene: hoy)
        switch self {
        case .mes:
            return RangoDeMeses(mes: actual.desplazado(desplazamiento))
        case .trimestre:
            let fin = actual.desplazado(3 * desplazamiento)
            return RangoDeMeses(inicio: fin.desplazado(-2), fin: fin)
        case .anio:
            let año = actual.año + desplazamiento
            return RangoDeMeses(inicio: Mes(año: año, numero: 1), fin: Mes(año: año, numero: 12))
        case .doceMeses:
            let fin = actual.desplazado(12 * desplazamiento)
            return RangoDeMeses(inicio: fin.desplazado(-11), fin: fin)
        }
    }
}
