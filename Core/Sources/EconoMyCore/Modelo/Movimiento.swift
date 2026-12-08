import Foundation

/// Por dónde entró un movimiento.
public enum OrigenMovimiento: String, Codable, Sendable, CaseIterable {
    case applePay, manual, texto, importacion, recurrente, plan, ticket
}

/// Quién metió el dinero en una cuenta compartida.
public enum Aportante: String, Codable, Sendable, CaseIterable {
    case yo, pareja
}

/// Quién puso la categoría: una regla, la IA o el propio usuario.
public enum OrigenCategoria: String, Codable, Sendable {
    case regla, ia, usuario
}

public enum EstadoMovimiento: String, Codable, Sendable {
    /// Entró solo (Apple Pay, extracto...) y nadie lo ha mirado todavía. Ya cuenta en los totales.
    case porRevisar
    case confirmado
}

/// La línea de un extracto que respalda un movimiento: lo que el banco dice de él.
public struct ApunteBancario: Hashable, Sendable {
    public var fecha: Date
    public var importe: Decimal
    public var concepto: String

    public init(fecha: Date, importe: Decimal, concepto: String) {
        self.fecha = fecha
        self.importe = importe
        self.concepto = concepto
    }
}

/// Un ingreso o un gasto en una cuenta. Importe negativo = gasto.
public struct Movimiento: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var fecha: Date
    public var importe: Decimal
    /// Texto tal como llegó del banco o de Apple Pay ("MERCADONA 1234 VALENCIA").
    public var conceptoOriginal: String
    /// Nombre limpio del comercio ("Mercadona").
    public var comercio: String
    public var nota: String
    public var origen: OrigenMovimiento
    public var estado: EstadoMovimiento
    public var cuentaID: UUID?
    public var categoriaID: UUID?
    public var origenCategoria: OrigenCategoria?
    /// Si es una transferencia entre cuentas propias, el movimiento de la otra cuenta.
    public var transferenciaPar: UUID?
    /// En una cuenta compartida, quién hizo esta aportación (solo en ingresos).
    public var aportante: Aportante?
    /// La línea del extracto que lo creó, o la que se emparejó con él al importar. Con ella el
    /// movimiento queda respaldado por el banco: ninguna otra línea puede darse por «ya estaba»
    /// a su costa, aunque después se le cambie la fecha o el importe.
    public var banco: ApunteBancario?
    /// El movimiento de otra cuenta con el que el usuario dijo «No es un traspaso»: esa pareja
    /// no se vuelve a enlazar ni a proponer.
    public var traspasoDescartado: UUID?
    /// La importación que lo creó (`LoteDeImportacion`), para poder deshacerla.
    public var lote: UUID?
    /// El traspaso lo apuntó el usuario a mano: no depende de ninguna pista ni se revisa solo.
    public var traspasoManual: Bool
    /// El nombre de la tarjeta con la que se pagó, tal como lo manda Cartera. Si no es de
    /// ninguna cuenta, la app pide asociarla.
    public var tarjeta: String?

    public init(
        id: UUID = UUID(),
        fecha: Date,
        importe: Decimal,
        conceptoOriginal: String = "",
        comercio: String = "",
        nota: String = "",
        origen: OrigenMovimiento = .manual,
        estado: EstadoMovimiento = .confirmado,
        cuentaID: UUID? = nil,
        categoriaID: UUID? = nil,
        origenCategoria: OrigenCategoria? = nil,
        transferenciaPar: UUID? = nil,
        aportante: Aportante? = nil,
        banco: ApunteBancario? = nil,
        traspasoDescartado: UUID? = nil,
        lote: UUID? = nil,
        traspasoManual: Bool = false,
        tarjeta: String? = nil
    ) {
        self.lote = lote
        self.traspasoManual = traspasoManual
        self.tarjeta = tarjeta
        self.id = id
        self.fecha = fecha
        self.importe = importe
        self.conceptoOriginal = conceptoOriginal
        self.comercio = comercio
        self.nota = nota
        self.origen = origen
        self.estado = estado
        self.cuentaID = cuentaID
        self.categoriaID = categoriaID
        self.origenCategoria = origenCategoria
        self.transferenciaPar = transferenciaPar
        self.aportante = aportante
        self.banco = banco
        self.traspasoDescartado = traspasoDescartado
    }

    public var esTransferencia: Bool { transferenciaPar != nil }

    /// Lo que el banco dice de este movimiento, si salió de un extracto o se emparejó con una
    /// de sus líneas. Los importados antes de guardarse la línea responden con sus propios datos.
    public var respaldoBancario: ApunteBancario? {
        if let banco { return banco }
        guard origen == .importacion else { return nil }
        return ApunteBancario(fecha: fecha, importe: importe, concepto: conceptoOriginal)
    }
}

extension Movimiento: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, fecha, importe, conceptoOriginal, comercio, nota, origen, estado
        case cuentaID, categoriaID, origenCategoria, transferenciaPar, aportante
        case bancoFecha, bancoImporte, bancoConcepto, traspasoDescartado
        case lote, traspasoManual, tarjeta
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        fecha = try c.decode(Date.self, forKey: .fecha)
        importe = try c.decodificarImporte(clave: .importe)
        conceptoOriginal = try c.decode(String.self, forKey: .conceptoOriginal)
        comercio = try c.decode(String.self, forKey: .comercio)
        nota = try c.decode(String.self, forKey: .nota)
        origen = try c.decode(OrigenMovimiento.self, forKey: .origen)
        estado = try c.decode(EstadoMovimiento.self, forKey: .estado)
        cuentaID = try c.decodeIfPresent(UUID.self, forKey: .cuentaID)
        categoriaID = try c.decodeIfPresent(UUID.self, forKey: .categoriaID)
        origenCategoria = try c.decodeIfPresent(OrigenCategoria.self, forKey: .origenCategoria)
        transferenciaPar = try c.decodeIfPresent(UUID.self, forKey: .transferenciaPar)
        aportante = try c.decodeIfPresent(Aportante.self, forKey: .aportante)
        if let fechaBanco = try c.decodeIfPresent(Date.self, forKey: .bancoFecha), c.contains(.bancoImporte) {
            banco = ApunteBancario(
                fecha: fechaBanco,
                importe: try c.decodificarImporte(clave: .bancoImporte),
                concepto: try c.decodeIfPresent(String.self, forKey: .bancoConcepto) ?? "")
        } else {
            banco = nil
        }
        traspasoDescartado = try c.decodeIfPresent(UUID.self, forKey: .traspasoDescartado)
        lote = try c.decodeIfPresent(UUID.self, forKey: .lote)
        traspasoManual = try c.decodeIfPresent(Bool.self, forKey: .traspasoManual) ?? false
        tarjeta = try c.decodeIfPresent(String.self, forKey: .tarjeta)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(fecha, forKey: .fecha)
        try c.codificar(importe: importe, clave: .importe)
        try c.encode(conceptoOriginal, forKey: .conceptoOriginal)
        try c.encode(comercio, forKey: .comercio)
        try c.encode(nota, forKey: .nota)
        try c.encode(origen, forKey: .origen)
        try c.encode(estado, forKey: .estado)
        try c.encodeIfPresent(cuentaID, forKey: .cuentaID)
        try c.encodeIfPresent(categoriaID, forKey: .categoriaID)
        try c.encodeIfPresent(origenCategoria, forKey: .origenCategoria)
        try c.encodeIfPresent(transferenciaPar, forKey: .transferenciaPar)
        try c.encodeIfPresent(aportante, forKey: .aportante)
        if let banco {
            try c.encode(banco.fecha, forKey: .bancoFecha)
            try c.codificar(importe: banco.importe, clave: .bancoImporte)
            try c.encode(banco.concepto, forKey: .bancoConcepto)
        }
        try c.encodeIfPresent(traspasoDescartado, forKey: .traspasoDescartado)
        try c.encodeIfPresent(lote, forKey: .lote)
        if traspasoManual { try c.encode(true, forKey: .traspasoManual) }
        try c.encodeIfPresent(tarjeta, forKey: .tarjeta)
    }
}
