import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Paso 6.9: un solo arranque coordinado; al volver a primer plano, solo lo que toca.
@MainActor
@Suite("Trabajos de arranque")
struct TrabajosDeArranqueTests {
    private typealias Trabajo = TrabajosDeArranque.Trabajo

    /// Apunta los trabajos que se lanzan.
    @MainActor
    private final class Cuaderno {
        var lanzados: [Trabajo] = []
    }

    private let mediodia = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12)) ?? .now

    @Test("Dos vueltas seguidas lanzan cada trabajo una vez")
    func dosVueltasSeguidas() async {
        let trabajos = TrabajosDeArranque()
        let cuaderno = Cuaderno()

        let primera = await trabajos.vuelta(ahora: mediodia) { cuaderno.lanzados.append($0) }
        let segunda = await trabajos.vuelta(ahora: mediodia.addingTimeInterval(1)) { cuaderno.lanzados.append($0) }

        #expect(primera == Trabajo.allCases)
        #expect(segunda.isEmpty)
        #expect(cuaderno.lanzados == Trabajo.allCases)
    }

    @Test("Si se pide otra vuelta mientras una está en marcha, no se lanza nada por duplicado")
    func vueltasALaVez() async {
        let trabajos = TrabajosDeArranque()
        let cuaderno = Cuaderno()
        let ahora = mediodia

        // Como al arrancar: la tarea de arranque y el paso a activa, casi a la vez.
        let arranque = Task {
            await trabajos.vuelta(ahora: ahora) { trabajo in
                cuaderno.lanzados.append(trabajo)
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
        let alActivarse = Task {
            await trabajos.vuelta(ahora: ahora) { trabajo in
                cuaderno.lanzados.append(trabajo)
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
        let hechos = await arranque.value + alActivarse.value

        #expect(hechos.count == Trabajo.allCases.count)
        #expect(cuaderno.lanzados.sorted { $0.rawValue < $1.rawValue } == Trabajo.allCases.sorted { $0.rawValue < $1.rawValue })
        #expect(!trabajos.enMarcha)
    }

    @Test("Al volver a primer plano solo se hace lo que toca")
    func alVolver() async {
        let trabajos = TrabajosDeArranque()
        await trabajos.vuelta(ahora: mediodia) { _ in }

        // A los diez segundos, nada.
        let enseguida = await trabajos.vuelta(ahora: mediodia.addingTimeInterval(10)) { _ in }
        #expect(enseguida.isEmpty)

        // A los dos minutos: lo que puede haber llegado con la app fuera.
        let aLosDosMinutos = await trabajos.vuelta(ahora: mediodia.addingTimeInterval(120)) { _ in }
        #expect(aLosDosMinutos == [.categorizar, .presupuestos])

        // A la media hora, también los precios.
        let aLaMediaHora = await trabajos.vuelta(ahora: mediodia.addingTimeInterval(1800)) { _ in }
        #expect(aLaMediaHora == [.categorizar, .presupuestos, .precios])

        // Esa misma tarde, lo de una vez al día sigue sin repetirse.
        let porLaTarde = await trabajos.vuelta(ahora: mediodia.addingTimeInterval(6 * 3600)) { _ in }
        #expect(porLaTarde == [.categorizar, .presupuestos, .precios])

        // Al día siguiente, todo.
        let alDiaSiguiente = await trabajos.vuelta(ahora: mediodia.addingTimeInterval(20 * 3600)) { _ in }
        #expect(alDiaSiguiente == Trabajo.allCases)
    }

    @Test("Pasada la medianoche toca lo de una vez al día, aunque haga poco de la última vuelta")
    func cambioDeDia() async {
        let trabajos = TrabajosDeArranque()
        let casiMedianoche = Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 23, minute: 59, second: 50)) ?? .now
        await trabajos.vuelta(ahora: casiMedianoche) { _ in }

        // Veinte segundos después ya es día 1: el resumen del mes y los avisos de pagos tocan.
        let yaEsDiaUno = await trabajos.vuelta(ahora: casiMedianoche.addingTimeInterval(20)) { _ in }
        #expect(yaEsDiaUno == [.aportaciones, .resumen, .pagos])
    }

    @Test("Tras restaurar una copia, todo vuelve a tocar")
    func trasRestaurar() async {
        let trabajos = TrabajosDeArranque()
        await trabajos.vuelta(ahora: mediodia) { _ in }
        trabajos.olvidar()
        let despues = await trabajos.vuelta(ahora: mediodia.addingTimeInterval(1)) { _ in }
        #expect(despues == Trabajo.allCases)
    }

    @Test("Cada trabajo tiene su ritmo")
    func ritmos() {
        #expect(TrabajosDeArranque.ritmo(de: .categorizar) == .cada(30))
        #expect(TrabajosDeArranque.ritmo(de: .presupuestos) == .cada(60))
        #expect(TrabajosDeArranque.ritmo(de: .precios) == .cada(900))
        for trabajo in [Trabajo.aportaciones, .resumen, .pagos] {
            #expect(TrabajosDeArranque.ritmo(de: trabajo) == .unaVezAlDia)
        }
    }
}
