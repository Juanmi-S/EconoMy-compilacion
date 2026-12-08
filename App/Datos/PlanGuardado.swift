import EconoMyCore
import Foundation
import SwiftData

@Model
final class PlanGuardado {
    var id: UUID = UUID()
    var activoID: UUID = UUID()
    var importe: Decimal = 0
    var periodicidadRaw: String = PeriodicidadPlan.mensual.rawValue
    var dia: Int = 1
    var inicio: Date = Date()
    var activo: Bool = true
    var generadoHasta: Date? = nil

    init(_ plan: PlanDeInversion) {
        id = plan.id
        activoID = plan.activoID
        importe = plan.importe
        periodicidadRaw = plan.periodicidad.rawValue
        dia = plan.dia
        inicio = plan.inicio
        activo = plan.activo
        generadoHasta = plan.generadoHasta
    }

    var periodicidad: PeriodicidadPlan {
        get { PeriodicidadPlan(rawValue: periodicidadRaw) ?? .mensual }
        set { periodicidadRaw = newValue.rawValue }
    }

    var nucleo: PlanDeInversion {
        PlanDeInversion(
            id: id, activoID: activoID, importe: importe, periodicidad: periodicidad, dia: dia,
            inicio: inicio, activo: activo, generadoHasta: generadoHasta)
    }
}
