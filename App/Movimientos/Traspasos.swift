import EconoMyCore
import Foundation
import SwiftData

/// Los traspasos apuntados a mano entre dos cuentas propias (PRD, CAP-6). El núcleo
/// (`Transferencias.manual`) dice cómo son; esto los lleva al almacén.
@MainActor
enum Traspasos {
    /// Las cuentas entre las que se puede apuntar un traspaso: las tuyas (no las compartidas)
    /// que no estén archivadas.
    static func cuentasPosibles(_ cuentas: [CuentaGuardada]) -> [CuentaGuardada] {
        cuentas.filter { !$0.compartida && !$0.archivada }
    }

    /// Los dos lados de un traspaso guardado.
    struct Lados {
        let salida: MovimientoGuardado
        let entrada: MovimientoGuardado
    }

    /// Los dos lados del traspaso apuntado a mano del que `movimiento` es uno; `nil` si no es
    /// un traspaso a mano o si su pareja ya no existe.
    static func lados(de movimiento: MovimientoGuardado, en contexto: ModelContext) -> Lados? {
        guard movimiento.traspasoManual, let idPareja = movimiento.transferenciaPar else { return nil }
        var busqueda = FetchDescriptor<MovimientoGuardado>(predicate: #Predicate { $0.id == idPareja })
        busqueda.fetchLimit = 1
        guard let pareja = contexto.leer(busqueda).first, pareja.transferenciaPar == movimiento.id else { return nil }
        return movimiento.importe < 0
            ? Lados(salida: movimiento, entrada: pareja)
            : Lados(salida: pareja, entrada: movimiento)
    }

    /// El otro lado de un traspaso, sea apuntado a mano o encontrado al importar.
    static func pareja(de movimiento: MovimientoGuardado, en contexto: ModelContext) -> MovimientoGuardado? {
        guard let idPareja = movimiento.transferenciaPar else { return nil }
        var busqueda = FetchDescriptor<MovimientoGuardado>(predicate: #Predicate { $0.id == idPareja })
        busqueda.fetchLimit = 1
        return contexto.leer(busqueda).first
    }

    /// «No es un traspaso»: suelta los dos lados, que vuelven a contar como gasto y como
    /// ingreso, y lo recuerda para no volver a enlazarlos ni a proponerlos. Devuelve `false`
    /// si no era un traspaso o no se ha podido guardar.
    @discardableResult
    static func descartar(_ movimiento: MovimientoGuardado, en contexto: ModelContext) -> Bool {
        guard let idPareja = movimiento.transferenciaPar else { return false }
        let otroLado = pareja(de: movimiento, en: contexto)
        let par = movimiento.importe < 0
            ? ParDeTransferencia(salida: movimiento.id, entrada: idPareja)
            : ParDeTransferencia(salida: idPareja, entrada: movimiento.id)
        let lados = [movimiento] + (otroLado.map { [$0] } ?? [])
        let sueltos = Transferencias.descartar(par, en: lados.map(\.nucleo))
        for (guardado, suelto) in zip(lados, sueltos) {
            guardado.transferenciaPar = suelto.transferenciaPar
            guardado.traspasoDescartado = suelto.traspasoDescartado
            guardado.traspasoManual = false
        }
        return contexto.guardar()
    }

    /// Apunta un traspaso nuevo y guarda. Devuelve por qué no se puede, o `nil` si se ha
    /// apuntado (si falla el guardado, lo dice la alerta de siempre y no queda nada a medias).
    @discardableResult
    static func apuntar(
        importe: Decimal, fecha: Date, origen: Cuenta, destino: Cuenta, nota: String, en contexto: ModelContext
    ) -> Transferencias.ProblemaDeTraspaso? {
        do {
            let traspaso = try Transferencias.manual(
                importe: importe, fecha: fecha, origen: origen, destino: destino, nota: nota)
            contexto.insert(MovimientoGuardado(traspaso.salida))
            contexto.insert(MovimientoGuardado(traspaso.entrada))
            contexto.guardar()
            return nil
        } catch {
            return error as? Transferencias.ProblemaDeTraspaso ?? .importe
        }
    }

    /// Cambia los dos lados de un traspaso a la vez y guarda.
    @discardableResult
    static func cambiar(
        _ lados: Lados, importe: Decimal, fecha: Date, origen: Cuenta, destino: Cuenta, nota: String,
        en contexto: ModelContext
    ) -> Transferencias.ProblemaDeTraspaso? {
        do {
            let cambiado = try Transferencias.cambiar(
                salida: lados.salida.nucleo, entrada: lados.entrada.nucleo,
                importe: importe, fecha: fecha, origen: origen, destino: destino, nota: nota)
            copiar(cambiado.salida, a: lados.salida)
            copiar(cambiado.entrada, a: lados.entrada)
            contexto.guardar()
            return nil
        } catch {
            return error as? Transferencias.ProblemaDeTraspaso ?? .importe
        }
    }

    private static func copiar(_ movimiento: Movimiento, a guardado: MovimientoGuardado) {
        guardado.importe = movimiento.importe
        guardado.fecha = movimiento.fecha
        guardado.cuentaID = movimiento.cuentaID
        guardado.comercio = movimiento.comercio
        guardado.nota = movimiento.nota
        guardado.categoriaID = movimiento.categoriaID
        guardado.origenCategoria = movimiento.origenCategoria
        guardado.estado = movimiento.estado
    }
}
