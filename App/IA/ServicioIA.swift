import EconoMyCore
import Foundation
import FoundationModels
import Synchronization

/// Lo que la app pide a un modelo de lenguaje (TRD, Apple Intelligence).
/// El modelo nunca decide cifras: el código valida todo lo que devuelve.
protocol ServicioIA: Sendable {
    var disponible: Bool { get }

    /// Nombre de una de `categorias`, o nil si no hay sugerencia.
    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String?

    /// Interpreta una frase como "45 € cena con amigos ayer".
    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte?

    /// Lee un ticket de un comercio sin lector propio (texto de un PDF o del OCR).
    func leerTicket(_ texto: String) async -> Ticket?

    /// Convierte una pregunta a Emy en una consulta, con las categorías y comercios del usuario.
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta?

    /// Redacta el resumen del mes a partir de sus hechos, sin cambiar ninguna cifra.
    func redactarResumen(_ hechos: [String], mes: String) async -> String?

    /// Pide al sistema que vaya cargando el modelo: se llama al abrir Emy, para que la primera
    /// pregunta no pague la carga en frío.
    func precalentar() async
}

extension ServicioIA {
    /// Quien no tiene nada que cargar (los modelos de prueba) no hace nada.
    func precalentar() async {}
}

/// Ejecuta `trabajo` y devuelve nil si tarda más de `segundos`.
///
/// Si se da `operacion` y el tiempo vence, queda una línea de «tiempo agotado» en el registro de
/// diagnóstico (solo la operación y lo que ha esperado, nunca la pregunta ni la respuesta). Es
/// el único sitio que lo anota: así un vencimiento nunca se registra dos veces ni se queda sin
/// registrar, distinto del error que lanza el modelo, que anota quien lo captura. Sin
/// `operacion` (la evaluación de la IA, que cuenta sus propios fallos) no se anota nada.
func conLimite<T: Sendable>(
    segundos: Double, operacion: OperacionDiagnosticada? = nil, registro: Diagnostico = .compartido,
    _ trabajo: @escaping @Sendable () async -> T?
) async -> T? {
    let inicio = ContinuousClock.now
    // El segundo valor dice si quien ha llegado primero es el reloj: un `nil` del trabajo (el
    // modelo no ha entendido, o ha fallado y ya lo ha anotado) no es un vencimiento.
    //
    // El trabajo y el reloj son tareas sueltas, no hijas de un grupo: un grupo no termina hasta
    // que terminan todos sus hijos, y un modelo que tarda en atender la cancelación dejaría el
    // límite sin efecto. Así, al vencer el tiempo se vuelve ya y la tarea del trabajo, cancelada,
    // acaba cuando pueda sin que nadie la espere.
    let carrera = CarreraConLimite<T>()
    let (valor, agotado): (T?, Bool) = await withTaskCancellationHandler {
        carrera.guardar(Task {
            let resultado = await trabajo()
            carrera.entregar((resultado, false))
        })
        carrera.guardar(Task {
            do {
                try await Task.sleep(for: .seconds(segundos))
                carrera.entregar((nil, true))
            } catch {
                // Cancelada: ya ha ganado el trabajo, o quien nos llama ya no espera.
            }
        })
        return await carrera.esperar()
    } onCancel: {
        // Quien nos llama ya no espera: se vuelve sin vencimiento, como antes.
        carrera.entregar((nil, false))
    }
    if agotado, let operacion {
        registro.tiempoAgotado(operacion, segundos: Diagnostico.segundos(desde: inicio))
    }
    return valor
}

/// La carrera entre el trabajo y el reloj de `conLimite`: gana quien llama primero a `entregar`,
/// que reanuda a quien espera una sola vez y cancela las dos tareas; las demás llamadas no hacen
/// nada. Es seguro llamarla desde cualquier hilo y en cualquier orden (también antes de `esperar`).
private final class CarreraConLimite<T: Sendable>: Sendable {
    private struct Estado {
        var continuacion: CheckedContinuation<(T?, Bool), Never>?
        var resultado: (T?, Bool)?
        var entregado = false
        var tareas: [Task<Void, Never>] = []
    }

    private let estado = Mutex(Estado())

    /// Espera al primer resultado entregado.
    func esperar() async -> (T?, Bool) {
        await withCheckedContinuation { (continuacion: CheckedContinuation<(T?, Bool), Never>) in
            let listo = estado.withLock { estado -> (T?, Bool)? in
                if let resultado = estado.resultado { return resultado }
                estado.continuacion = continuacion
                return nil
            }
            if let listo { continuacion.resume(returning: listo) }
        }
    }

    func entregar(_ resultado: (T?, Bool)) {
        let salida = estado.withLock { estado -> (CheckedContinuation<(T?, Bool), Never>?, [Task<Void, Never>])? in
            guard !estado.entregado else { return nil }
            estado.entregado = true
            estado.resultado = resultado
            let continuacion = estado.continuacion
            estado.continuacion = nil
            let tareas = estado.tareas
            estado.tareas = []
            return (continuacion, tareas)
        }
        guard let (continuacion, tareas) = salida else { return }
        continuacion?.resume(returning: resultado)
        for tarea in tareas { tarea.cancel() }
    }

    /// Recuerda una tarea para cancelarla al terminar la carrera; si ya ha terminado, la cancela ya.
    func guardar(_ tarea: Task<Void, Never>) {
        let terminada = estado.withLock { estado -> Bool in
            if estado.entregado { return true }
            estado.tareas.append(tarea)
            return false
        }
        if terminada { tarea.cancel() }
    }
}

// MARK: - Foundation Models
