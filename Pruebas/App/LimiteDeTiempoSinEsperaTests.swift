import Foundation
import Testing
@testable import EconoMy

/// Auditoría, I9: `conLimite` vuelve cuando vence el tiempo aunque el trabajo no atienda la
/// cancelación (un modelo que tarda en responder), en vez de esperarle.
@Suite("El límite de tiempo de la IA limita de verdad", .serialized)
struct LimiteDeTiempoSinEsperaTests {

    /// Espera a que el trabajo haya empezado.
    private func esperarLlegada(_ compuerta: Compuerta) async {
        for _ in 0..<300 {
            if await compuerta.llegadas > 0 { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("El trabajo no ha llegado a empezar")
    }

    @Test("Un trabajo que ignora la cancelación y tarda más que el límite no hace esperar a quien lo llama")
    func trabajoQueIgnoraLaCancelacion() async {
        let compuerta = Compuerta()
        // Si la implementación espera al trabajo, esto lo libera a los 4 s y la prueba lo nota.
        let liberar = Task {
            try? await Task.sleep(for: .seconds(4))
            await compuerta.abrir()
        }
        let registro = Diagnostico(archivo: nil)
        let inicio = ContinuousClock.now
        let resultado: Int? = await conLimite(segundos: 0.2, operacion: .interpretarApunte, registro: registro) {
            // Una continuación no se cancela: es un trabajo sordo a la cancelación.
            await compuerta.pasar()
            return 7
        }
        let tardado = ContinuousClock.now - inicio
        await compuerta.abrir()
        liberar.cancel()

        #expect(resultado == nil)
        #expect(tardado < .seconds(2))
        // El vencimiento se anota una sola vez.
        #expect(registro.registro.entradas.map(\.operacion) == [.interpretarApunte])
    }

    @Test("El resultado del trabajo, a tiempo, es el que se devuelve, y un nil del trabajo no es un vencimiento")
    func aTiempo() async {
        let registro = Diagnostico(archivo: nil)
        let valor: Int? = await conLimite(segundos: 5, operacion: .leerTicketConIA, registro: registro) { 7 }
        let nada: Int? = await conLimite(segundos: 5, operacion: .leerTicketConIA, registro: registro) { nil }
        #expect(valor == 7)
        #expect(nada == nil)
        #expect(registro.registro.entradas.isEmpty)
    }

    @Test("Si quien llama se cancela, vuelve enseguida y sin anotar un vencimiento")
    func llamadorCancelado() async {
        let compuerta = Compuerta()
        let registro = Diagnostico(archivo: nil)
        let tarea = Task { () -> Int? in
            await conLimite(segundos: 30, operacion: .interpretarApunte, registro: registro) {
                await compuerta.pasar()
                return 1
            }
        }
        await esperarLlegada(compuerta)
        let inicio = ContinuousClock.now
        tarea.cancel()
        let resultado = await tarea.value
        let tardado = ContinuousClock.now - inicio
        await compuerta.abrir()

        #expect(resultado == nil)
        #expect(tardado < .seconds(5))
        #expect(registro.registro.entradas.isEmpty)
    }
}
