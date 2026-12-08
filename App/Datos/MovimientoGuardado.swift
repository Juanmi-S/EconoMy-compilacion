import EconoMyCore
import Foundation
import SwiftData

@Model
final class MovimientoGuardado {
    // Las listas se piden por fecha, por estado («Por revisar») y por cuenta.
    #Index<MovimientoGuardado>([\.fecha], [\.estadoRaw], [\.cuentaID])

    var id: UUID = UUID()
    var fecha: Date = Date()
    var importe: Decimal = 0
    var conceptoOriginal: String = ""
    var comercio: String = ""
    var nota: String = ""
    var origenRaw: String = OrigenMovimiento.manual.rawValue
    var estadoRaw: String = EstadoMovimiento.confirmado.rawValue
    var cuentaID: UUID? = nil
    var categoriaID: UUID? = nil
    var origenCategoriaRaw: String? = nil
    var transferenciaPar: UUID? = nil
    var aportanteRaw: String? = nil
    /// La línea del extracto que lo respalda (ver `Movimiento.banco`), en tres campos.
    var bancoFecha: Date? = nil
    var bancoImporte: Decimal? = nil
    var bancoConcepto: String? = nil
    /// Con qué movimiento se dijo «No es un traspaso» (ver `Movimiento.traspasoDescartado`).
    var traspasoDescartado: UUID? = nil
    /// La importación que lo creó (ver `Movimiento.lote` y `LoteGuardado`).
    var loteID: UUID? = nil
    /// El traspaso lo apuntó el usuario a mano (ver `Movimiento.traspasoManual`).
    var traspasoManual: Bool = false
    /// El nombre de la tarjeta con la que se pagó, tal como lo mandó Cartera.
    var tarjeta: String? = nil

    init(_ movimiento: Movimiento) {
        id = movimiento.id
        fecha = movimiento.fecha
        importe = movimiento.importe
        conceptoOriginal = movimiento.conceptoOriginal
        comercio = movimiento.comercio
        nota = movimiento.nota
        origenRaw = movimiento.origen.rawValue
        estadoRaw = movimiento.estado.rawValue
        cuentaID = movimiento.cuentaID
        categoriaID = movimiento.categoriaID
        origenCategoriaRaw = movimiento.origenCategoria?.rawValue
        transferenciaPar = movimiento.transferenciaPar
        aportanteRaw = movimiento.aportante?.rawValue
        banco = movimiento.banco
        traspasoDescartado = movimiento.traspasoDescartado
        loteID = movimiento.lote
        traspasoManual = movimiento.traspasoManual
        tarjeta = movimiento.tarjeta
    }

    /// La línea del extracto que lo creó o que se emparejó con él al importar.
    var banco: ApunteBancario? {
        get {
            guard let bancoFecha, let bancoImporte else { return nil }
            return ApunteBancario(fecha: bancoFecha, importe: bancoImporte, concepto: bancoConcepto ?? "")
        }
        set {
            bancoFecha = newValue?.fecha
            bancoImporte = newValue?.importe
            bancoConcepto = newValue?.concepto
        }
    }

    var aportante: Aportante? {
        get { aportanteRaw.flatMap(Aportante.init(rawValue:)) }
        set { aportanteRaw = newValue?.rawValue }
    }

    var origenCategoria: OrigenCategoria? {
        get { origenCategoriaRaw.flatMap(OrigenCategoria.init(rawValue:)) }
        set { origenCategoriaRaw = newValue?.rawValue }
    }

    var origen: OrigenMovimiento {
        OrigenMovimiento(rawValue: origenRaw) ?? .manual
    }

    var estado: EstadoMovimiento {
        get { EstadoMovimiento(rawValue: estadoRaw) ?? .confirmado }
        set { estadoRaw = newValue.rawValue }
    }

    var nucleo: Movimiento {
        Movimiento(
            id: id, fecha: fecha, importe: importe, conceptoOriginal: conceptoOriginal,
            comercio: comercio, nota: nota, origen: origen, estado: estado,
            cuentaID: cuentaID, categoriaID: categoriaID, origenCategoria: origenCategoria,
            transferenciaPar: transferenciaPar, aportante: aportante, banco: banco,
            traspasoDescartado: traspasoDescartado, lote: loteID, traspasoManual: traspasoManual, tarjeta: tarjeta)
    }

    /// Lo que se muestra como título del movimiento.
    var titulo: String {
        if !comercio.isEmpty { return comercio }
        if !conceptoOriginal.isEmpty { return conceptoOriginal }
        return importe < 0 ? "Gasto" : "Ingreso"
    }
}
