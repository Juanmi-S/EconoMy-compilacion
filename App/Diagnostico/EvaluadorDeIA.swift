import EconoMyCore
import Foundation

/// Pasa por la IA los 100 comercios inventados de la evaluación (TRD) y cuenta cuántos acierta
/// y cuánto tarda. No usa ni toca los datos del usuario.
@MainActor
enum EvaluadorDeIA {

    /// Evalúa los casos de uno en uno, avisando del avance. Si la tarea se cancela, devuelve lo
    /// que lleve. Una evaluación completa deja en el registro su tiempo medio y sus aciertos.
    static func evaluar(
        ia: any ServicioIA,
        casos: [EvaluacionDeIA.Caso] = EvaluacionDeIA.casos,
        limite: Double = 10,
        registro: Diagnostico = .compartido,
        avance: (Int) -> Void = { _ in }
    ) async -> EvaluacionDeIA.Resultado {
        let categorias = EvaluacionDeIA.categorias
        var respuestas: [EvaluacionDeIA.Respuesta] = []
        for caso in casos {
            if Task.isCancelled { break }
            let inicio = ContinuousClock.now
            let sugerida = await conLimite(segundos: limite) {
                await ia.sugerirCategoria(
                    comercio: caso.comercio, importe: caso.importe, categorias: categorias, ejemplos: [])
            }
            if Task.isCancelled { break }
            respuestas.append(EvaluacionDeIA.Respuesta(
                caso: caso, sugerida: sugerida, segundos: Diagnostico.segundos(desde: inicio)))
            avance(respuestas.count)
        }
        let resultado = EvaluacionDeIA.resultado(respuestas)
        if resultado.total == casos.count, !casos.isEmpty {
            registro.tiempo(.evaluacionDeIA, segundos: resultado.segundosDeMedia, cuenta: resultado.aciertos)
        }
        return resultado
    }
}
