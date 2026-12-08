import EconoMyCore
import Foundation
import SwiftData

/// Lo que el usuario decide sobre sus pagos recurrentes: descartar uno que la app detectó,
/// recuperarlo, corregirlo o añadir uno a mano. Cada decisión se guarda como un ajuste
/// (`AjusteRecurrenteGuardado`); las transacciones no se tocan.
@MainActor
enum PagosRecurrentes {

    /// Lo que se deja escrito en el formulario.
    struct Campos: Equatable {
        var comercio: String
        /// Con su signo: negativo si es un pago.
        var importe: Decimal
        var periodicidad: Periodicidad
        var proximaFecha: Date
        var categoriaID: UUID?
        var cuentaID: UUID?
    }

    /// «No es un pago recurrente»: uno detectado deja de salir en la lista, en Inicio y en los
    /// avisos, también cuando llegue su siguiente cargo (se puede recuperar). Uno añadido a
    /// mano se borra.
    @discardableResult
    static func descartar(_ recurrente: Recurrente, ahora: Date = .now, en contexto: ModelContext) -> Bool {
        if let manual = AjustesRecurrentes.idDelManual(recurrente) {
            return Borrador.borrar(.ajusteRecurrente(manual), en: contexto) == nil
        }
        if let anterior = ajuste(de: recurrente.id, en: contexto) {
            // Si lo había corregido, la corrección se conserva por si lo recupera.
            anterior.descartado = true
        } else {
            contexto.insert(AjusteRecurrenteGuardado(
                AjusteRecurrente(recurrente: recurrente.id, descartado: true, creadoEn: ahora)))
        }
        return contexto.guardar()
    }

    /// Vuelve a salir uno descartado, con lo que se le hubiera corregido antes.
    @discardableResult
    static func recuperar(_ ajusteID: UUID, en contexto: ModelContext) -> Bool {
        let guardados = contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>())
        guard let guardado = guardados.first(where: { $0.id == ajusteID }) else { return false }
        guard guardado.nucleo.corrigeAlgo else {
            // Solo lo descartaba: sin el ajuste, vale lo detectado.
            return Borrador.borrar(.ajusteRecurrente(ajusteID), en: contexto) == nil
        }
        guardado.descartado = false
        return contexto.guardar()
    }

    /// Guarda cómo ha dejado el usuario un pago detectado: solo lo que cambia respecto a lo
    /// que la app detecta, para que lo demás siga al día con las transacciones. Si ya no
    /// cambia nada, la corrección anterior se quita.
    @discardableResult
    static func corregir(
        _ detectado: Recurrente, con campos: Campos, ahora: Date = .now, en contexto: ModelContext
    ) -> Bool {
        let anterior = ajuste(de: detectado.id, en: contexto)
        let correccion = AjustesRecurrentes.correccion(
            de: detectado, id: anterior?.id ?? UUID(), comercio: campos.comercio, importe: campos.importe,
            periodicidad: campos.periodicidad, proximaFecha: campos.proximaFecha,
            categoriaID: campos.categoriaID, cuentaID: campos.cuentaID, ahora: ahora)
        guard let correccion else {
            guard let anterior else { return true }
            return Borrador.borrar(.ajusteRecurrente(anterior.id), en: contexto) == nil
        }
        if let anterior {
            anterior.descartado = false
            copiar(correccion, en: anterior)
        } else {
            contexto.insert(AjusteRecurrenteGuardado(correccion))
        }
        return contexto.guardar()
    }

    /// Añade un pago recurrente a mano. Devuelve su identificador, o `nil` si le falta el
    /// nombre o el importe.
    @discardableResult
    static func anadir(_ campos: Campos, ahora: Date = .now, en contexto: ModelContext) -> UUID? {
        guard let nuevo = AjustesRecurrentes.nuevo(
            comercio: campos.comercio, importe: campos.importe, periodicidad: campos.periodicidad,
            proximaFecha: campos.proximaFecha, categoriaID: campos.categoriaID, cuentaID: campos.cuentaID, ahora: ahora)
        else { return nil }
        contexto.insert(AjusteRecurrenteGuardado(nuevo))
        return contexto.guardar() ? nuevo.id : nil
    }

    /// Cambia uno añadido a mano.
    @discardableResult
    static func cambiar(manual id: UUID, por campos: Campos, en contexto: ModelContext) -> Bool {
        let guardados = contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>())
        guard let guardado = guardados.first(where: { $0.id == id }),
              let cambiado = AjustesRecurrentes.nuevo(
                id: id, comercio: campos.comercio, importe: campos.importe, periodicidad: campos.periodicidad,
                proximaFecha: campos.proximaFecha, categoriaID: campos.categoriaID, cuentaID: campos.cuentaID,
                ahora: guardado.creadoEn)
        else { return false }
        copiar(cambiado, en: guardado)
        return contexto.guardar()
    }

    /// El ajuste de un pago detectado. Si hubiera más de uno (una copia antigua), el último,
    /// que es el que manda al aplicarlos.
    static func ajuste(de recurrente: String, en contexto: ModelContext) -> AjusteRecurrenteGuardado? {
        guard !recurrente.isEmpty else { return nil }
        return contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>())
            .filter { $0.recurrente == recurrente }
            .max { $0.creadoEn < $1.creadoEn }
    }

    private static func copiar(_ ajuste: AjusteRecurrente, en guardado: AjusteRecurrenteGuardado) {
        guardado.comercio = ajuste.comercio
        guardado.importe = ajuste.importe
        guardado.periodicidadRaw = ajuste.periodicidad?.rawValue
        guardado.proximaFecha = ajuste.proximaFecha
        guardado.categoriaID = ajuste.categoriaID
        guardado.cuentaID = ajuste.cuentaID
    }
}

/// Qué pago recurrente se está tocando en el formulario.
enum EdicionRecurrente: Identifiable {
    /// Uno nuevo, añadido a mano.
    case nuevo
    /// Uno de la lista, tal como se ve, y como lo detecta la app sin lo que el usuario le
    /// cambió (`nil` si se añadió a mano).
    case existente(Recurrente, detectado: Recurrente?)

    var id: String {
        switch self {
        case .nuevo: "nuevo"
        case .existente(let recurrente, _): recurrente.id
        }
    }

    var recurrente: Recurrente? {
        if case .existente(let recurrente, _) = self { return recurrente }
        return nil
    }

    var detectado: Recurrente? {
        if case .existente(_, let detectado) = self { return detectado }
        return nil
    }
}
