import EconoMyCore
import Foundation
import SwiftData

/// Lo que la app hace por su cuenta al abrirse y al volver a primer plano: categorizar lo
/// pendiente, generar las compras de los planes, avisar de presupuestos, el resumen del mes,
/// los avisos de pagos y los precios.
///
/// Antes se lanzaba todo en cada vuelta a primer plano, y dos veces al arrancar (la tarea de
/// arranque y el paso a activa). Ahora hay una sola vuelta a la vez y cada trabajo tiene su
/// ritmo: lo que puede haber cambiado mientras la app estaba fuera se mira enseguida; lo que
/// solo cambia con el día, una vez al día.
@MainActor
final class TrabajosDeArranque {
    static let compartido = TrabajosDeArranque()

    /// En el orden en que se hacen.
    enum Trabajo: String, CaseIterable, Sendable {
        /// Los pagos que llegaron del Atajo sin categoría.
        case categorizar
        /// Las compras pendientes de los planes de inversión.
        case aportaciones
        /// Presupuestos que han llegado al 80 % o al 100 %.
        case presupuestos
        /// El resumen del mes que acaba de cerrar.
        case resumen
        /// Los avisos de los próximos pagos recurrentes.
        case pagos
        /// Los precios de las inversiones, si están activados.
        case precios
    }

    enum Ritmo: Equatable {
        /// Como mucho una vez cada tantos segundos.
        case cada(TimeInterval)
        /// Una vez al día, y otra si cambia el día.
        case unaVezAlDia
    }

    static func ritmo(de trabajo: Trabajo) -> Ritmo {
        switch trabajo {
        // Un pago del Atajo puede haber llegado mientras la app estaba fuera.
        case .categorizar: .cada(30)
        case .presupuestos: .cada(60)
        // El servicio de precios ya espera 15 minutos entre dos peticiones.
        case .precios: .cada(15 * 60)
        // Solo cambian con el día: una compra programada, un mes que cierra, un cargo que se acerca.
        case .aportaciones, .resumen, .pagos: .unaVezAlDia
        }
    }

    private var ultimaVez: [Trabajo: Date] = [:]
    /// Hay una vuelta en marcha: otra que se pida mientras tanto no hace nada.
    private(set) var enMarcha = false

    /// Si ya toca repetir ese trabajo.
    func toca(_ trabajo: Trabajo, ahora: Date, calendario: Calendar = .madrid) -> Bool {
        guard let ultima = ultimaVez[trabajo] else { return true }
        switch Self.ritmo(de: trabajo) {
        case .cada(let segundos):
            // Si el reloj se ha movido hacia atrás, también toca.
            return ahora.timeIntervalSince(ultima) >= segundos || ahora < ultima
        case .unaVezAlDia:
            return !calendario.isDate(ultima, inSameDayAs: ahora)
        }
    }

    /// Una vuelta: hace, en orden, los trabajos que tocan. Devuelve los que ha hecho; ninguno
    /// si ya había otra vuelta en marcha.
    @discardableResult
    func vuelta(ahora: Date = .now, _ ejecutar: @MainActor (Trabajo) async -> Void) async -> [Trabajo] {
        guard !enMarcha else { return [] }
        enMarcha = true
        defer { enMarcha = false }

        var hechos: [Trabajo] = []
        for trabajo in Trabajo.allCases where toca(trabajo, ahora: ahora) {
            // Se apunta antes de empezar: si tarda, no se repite al volver.
            ultimaVez[trabajo] = ahora
            await ejecutar(trabajo)
            hechos.append(trabajo)
        }
        return hechos
    }

    /// Los datos han cambiado de golpe (una copia restaurada): la próxima vuelta lo hace todo.
    func olvidar() {
        ultimaVez = [:]
    }

    /// La vuelta de verdad, con los datos de la app.
    func vuelta(contexto: ModelContext) async {
        await vuelta { trabajo in
            await Self.hacer(trabajo, contexto: contexto)
        }
    }

    private static func hacer(_ trabajo: Trabajo, contexto: ModelContext) async {
        switch trabajo {
        case .categorizar:
            await Categorizador.categorizarPendientes(contexto: contexto, ia: IA.actual)
        case .aportaciones:
            ServicioInversiones.generarAportaciones(contexto: contexto)
        case .presupuestos:
            await AvisosDeControl.avisarDePresupuestos(contexto: contexto)
        case .resumen:
            await ServicioEmy.enviarResumenSiToca(contexto: contexto, ia: IA.actual)
        case .pagos:
            await AvisosDeControl.programarPagos(contexto: contexto)
        case .precios:
            await ServicioPrecios.actualizar(contexto: contexto)
        }
    }
}
