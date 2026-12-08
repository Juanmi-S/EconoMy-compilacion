import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Estadísticas no contaba el primer mes a medias como tal: con datos desde el 25 de octubre,
/// «Gasto medio» promediaba seis días de octubre con noviembre entero y noviembre salía con un
/// «+329 % que el periodo anterior».
@MainActor
@Suite("Estadísticas: medias y variación con un primer mes a medias")
struct MediasDeEstadisticasTests {
    private func dia(_ año: Int, _ mes: Int, _ dia: Int) -> Date {
        Calendar.madrid.date(from: DateComponents(year: año, month: mes, day: dia, hour: 12)) ?? .distantPast
    }

    /// 200 € en dos días de octubre (desde el 25) y 1000 € en noviembre.
    private var movimientos: [Movimiento] {
        [
            Movimiento(fecha: dia(2026, 10, 25), importe: -100),
            Movimiento(fecha: dia(2026, 10, 30), importe: -100),
            Movimiento(fecha: dia(2026, 11, 10), importe: -1000),
        ]
    }

    private func datos(tipo: TipoPeriodo, rango: RangoDeMeses, datos: [Movimiento], hoy: Date) -> DatosInformes {
        DatosInformes(rango: rango, tipo: tipo, hoy: hoy, movimientos: datos, categorias: [])
    }

    @Test("Con el primer mes a medias, la media mensual sale de noviembre y no hay variación")
    func primerMesAMedias() {
        let noviembre = RangoDeMeses(mes: Mes(año: 2026, numero: 11))
        let informes = datos(tipo: .mes, rango: noviembre, datos: movimientos, hoy: dia(2026, 12, 7))
        #expect(informes.mediaMensual(\.gastos) == 1000)
        #expect(informes.cambio(\.gastos) == nil)
    }

    @Test("Mirando un año, la media tampoco cuenta el primer mes a medias")
    func mediaDelAño() {
        let año = RangoDeMeses(inicio: Mes(año: 2026, numero: 1), fin: Mes(año: 2026, numero: 12))
        let informes = datos(tipo: .anio, rango: año, datos: movimientos, hoy: dia(2026, 12, 7))
        #expect(informes.mediaMensual(\.gastos) == 1000)
    }

    @Test("Con datos desde el día 3, octubre cuenta y la variación se enseña")
    func primerMesEntero() {
        var lista = movimientos
        lista.append(Movimiento(fecha: dia(2026, 10, 3), importe: -300))
        let noviembre = RangoDeMeses(mes: Mes(año: 2026, numero: 11))
        let informes = datos(tipo: .mes, rango: noviembre, datos: lista, hoy: dia(2026, 12, 7))
        // Octubre 500 y noviembre 1000: media 750 y +100 %.
        #expect(informes.mediaMensual(\.gastos) == 750)
        #expect(informes.cambio(\.gastos) != nil)
    }

    @Test("Sin ningún mes entero cerrado no hay media")
    func sinMesesEnteros() {
        let diciembre = RangoDeMeses(mes: Mes(año: 2026, numero: 12))
        let lista = [Movimiento(fecha: dia(2026, 11, 26), importe: -50)]
        let informes = datos(tipo: .mes, rango: diciembre, datos: lista, hoy: dia(2026, 12, 7))
        #expect(informes.mediaMensual(\.gastos) == nil)
    }
}
