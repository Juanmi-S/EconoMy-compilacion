import EconoMyCore
import Foundation

extension Mes {
    /// Día 15 a mediodía. Las gráficas por mes usan esta fecha y no el día 1 a las 00:00,
    /// que en otra zona horaria (por ejemplo, UTC) cae en el mes anterior.
    var mitad: Date {
        Calendar.madrid.date(byAdding: DateComponents(day: 14, hour: 12), to: inicio()) ?? inicio()
    }

    var esElActual: Bool { self == Mes(contiene: .now) }
}
