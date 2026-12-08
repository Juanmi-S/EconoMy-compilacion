import EconoMyCore
import Foundation
import SwiftData

/// Inversiones guardadas en la base de datos, pasadas a los tipos del núcleo.
@MainActor
enum ServicioInversiones {

    static func datos(contexto: ModelContext) -> DatosCartera {
        DatosCartera(
            activos: contexto.leer(FetchDescriptor<ActivoGuardado>()).map(\.nucleo),
            operaciones: contexto.leer(FetchDescriptor<OperacionGuardada>()).map(\.nucleo),
            precios: contexto.leer(FetchDescriptor<PrecioGuardado>()).map(\.nucleo))
    }

    /// Pone un plan en marcha o en pausa. Al reanudarlo sigue desde hoy: las fechas de la pausa
    /// se dan por pasadas y no se apuntan de golpe las aportaciones que no se hicieron.
    static func poner(_ plan: PlanGuardado, enMarcha: Bool, hoy: Date = .now) {
        if enMarcha && !plan.activo {
            plan.generadoHasta = max(plan.generadoHasta ?? hoy, hoy)
        }
        plan.activo = enMarcha
    }

    /// Por qué no se puede guardar una operación, o `nil` si se puede: vende más participaciones
    /// de las que había ese día, o deja sin ellas a una venta posterior.
    static func motivoParaNoGuardar(_ operacion: Operacion, entre operaciones: [Operacion]) -> String? {
        guard let descubierta = Cartera.ventaDescubierta(alGuardar: operacion, en: operaciones) else { return nil }
        let dia = Formato.fechaCorta(descubierta.venta.fecha)
        let habia = Formato.cantidad(descubierta.disponibles)
        if descubierta.venta.id == operacion.id {
            return descubierta.disponibles > 0
                ? "El \(dia) tenías \(Plural.de(texto: habia, "participación", "participaciones")): no puedes vender \(Formato.cantidad(operacion.cantidad))."
                : "El \(dia) no tenías participaciones que vender."
        }
        return "Con este cambio, la venta del \(dia) se quedaría sin participaciones: vende \(Formato.cantidad(descubierta.venta.cantidad)) y habría \(habia)."
    }

    /// Por qué no se pueden borrar unas operaciones de un activo, o `nil` si se puede.
    static func motivoParaNoBorrar(_ ids: Set<UUID>, de activoID: UUID, entre operaciones: [Operacion]) -> String? {
        guard let descubierta = Cartera.ventaDescubierta(alBorrar: ids, de: activoID, en: operaciones) else { return nil }
        return "La venta del \(Formato.fechaCorta(descubierta.venta.fecha)) se quedaría sin participaciones. Corrige o borra antes esa venta."
    }

    /// Crea las compras pendientes de los planes de inversión hasta hoy (PRD, INV-2).
    /// Se llama al abrir la app; cada fecha se genera una sola vez.
    static func generarAportaciones(contexto: ModelContext, hoy: Date = .now) {
        let planes = contexto.leer(FetchDescriptor<PlanGuardado>())
        guard !planes.isEmpty else { return }
        let generacion = PlanesDeInversion.generar(
            planes: planes.map(\.nucleo), datos: datos(contexto: contexto), hoy: hoy)
        for operacion in generacion.operaciones {
            contexto.insert(OperacionGuardada(operacion))
        }
        for actualizado in generacion.planes {
            planes.first { $0.id == actualizado.id }?.generadoHasta = actualizado.generadoHasta
        }
        contexto.guardar()
    }
}
