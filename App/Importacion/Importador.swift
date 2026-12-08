import EconoMyCore
import Foundation
import SwiftData

/// Guarda en el almacén lo que sale de revisar un extracto.
@MainActor
enum Importador {

    /// Crea lo nuevo, apunta en los pagos que ya estaban la línea del banco que los respalda
    /// (así ninguna otra línea se dará por repetida a su costa) y enlaza los traspasos entre
    /// cuentas propias en los que interviene algo nuevo: los que lo dicen en el concepto,
    /// solos; los que solo se proponían, si se confirmaron al revisar (`revisada.traspasos`).
    ///
    /// Apunta también la importación (`LoteGuardado`): qué creó y cómo estaba lo que cambió,
    /// para poder deshacerla después desde «Importaciones».
    ///
    /// Es idempotente: una transacción de `revisada.crear` cuyo id ya está guardado no se vuelve
    /// a crear, y un pago que ya lleva esa misma línea del banco no se vuelve a respaldar. Así,
    /// guardar dos veces la misma revisión (un doble toque) no duplica nada ni deja un segundo lote.
    ///
    /// Devuelve cuántas transacciones ha creado. Si falla, no deja nada a medias.
    @discardableResult
    static func guardar(
        _ revisada: ImportacionRevisada, cuenta: UUID? = nil, archivo: String = "", ahora: Date = .now,
        en contexto: ModelContext
    ) throws -> Int {
        let existentes = try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
        let cuentas = try contexto.fetch(FetchDescriptor<CuentaGuardada>())
        var porID = Dictionary(existentes.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
        // Lo que de verdad hay que hacer: sin lo que ya se hizo en una llamada anterior.
        var revisada = revisada
        revisada.crear = revisada.crear.filter { porID[$0.id] == nil }
        revisada.respaldar = revisada.respaldar.filter { porID[$0.movimientoID]?.banco != $0.linea.apunte }
        // Como estaba todo antes de tocar nada: de aquí salen los traspasos y lo que guarda el lote.
        let deAntes = existentes.map(\.nucleo)
        let idLote = UUID()

        let nuevos = revisada.crear.map { MovimientoGuardado($0) }
        for movimiento in nuevos {
            movimiento.loteID = idLote
        }

        // Se vuelven a buscar aquí, con lo que hay ahora: un traspaso confirmado solo se enlaza
        // si sigue siendo una propuesta válida (dos cuentas tuyas, sin enlazar ya con otro).
        let encontrados = Transferencias.alImportar(
            nuevos: nuevos.map(\.nucleo), existentes: deAntes, cuentas: cuentas.map(\.nucleo))
        let confirmados = Set(revisada.traspasos)
        let pares = encontrados.seguros + encontrados.sugeridos.filter { confirmados.contains($0) }

        // Una importación que no crea ni cambia nada no deja rastro.
        if !revisada.crear.isEmpty || !revisada.respaldar.isEmpty {
            contexto.insert(LoteGuardado(LoteDeImportacion.nuevo(
                id: idLote, fecha: ahora, cuentaID: cuenta, archivo: archivo,
                revisada: revisada, traspasos: pares, existentes: deAntes)))
        }

        for par in revisada.respaldar {
            porID[par.movimientoID]?.banco = par.linea.apunte
        }
        for movimiento in nuevos {
            contexto.insert(movimiento)
            porID[movimiento.id] = movimiento
        }
        for par in pares {
            porID[par.salida]?.transferenciaPar = par.entrada
            porID[par.entrada]?.transferenciaPar = par.salida
        }

        do {
            try contexto.save()
        } catch {
            contexto.rollback()
            throw error
        }
        return nuevos.count
    }
}
