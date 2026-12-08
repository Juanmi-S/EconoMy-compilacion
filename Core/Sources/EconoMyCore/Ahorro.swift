import Foundation

/// Una meta de ahorro (PRD, AHO-1): cuánto, para cuándo y en qué cuenta.
public struct Meta: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var nombre: String
    public var objetivo: Decimal
    public var fechaLimite: Date?
    /// La cuenta donde se guarda: su saldo es lo ahorrado.
    public var cuentaID: UUID?
    /// Símbolo de SF Symbols.
    public var icono: String

    public init(
        id: UUID = UUID(), nombre: String, objetivo: Decimal, fechaLimite: Date? = nil,
        cuentaID: UUID? = nil, icono: String = "target"
    ) {
        self.id = id
        self.nombre = nombre
        self.objetivo = objetivo
        self.fechaLimite = fechaLimite
        self.cuentaID = cuentaID
        self.icono = icono
    }
}

extension Meta: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, nombre, objetivo, fechaLimite, cuentaID, icono
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        nombre = try c.decode(String.self, forKey: .nombre)
        objetivo = try c.decodificarImporte(clave: .objetivo)
        fechaLimite = try c.decodeIfPresent(Date.self, forKey: .fechaLimite)
        cuentaID = try c.decodeIfPresent(UUID.self, forKey: .cuentaID)
        icono = try c.decodeIfPresent(String.self, forKey: .icono) ?? "target"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(nombre, forKey: .nombre)
        try c.codificar(importe: objetivo, clave: .objetivo)
        try c.encodeIfPresent(fechaLimite, forKey: .fechaLimite)
        try c.encodeIfPresent(cuentaID, forKey: .cuentaID)
        try c.encode(icono, forKey: .icono)
    }
}

/// Cómo va una meta.
public struct ProgresoMeta: Identifiable, Equatable, Sendable {
    public let meta: Meta
    public let ahorrado: Decimal
    /// Meses para aportar hasta la fecha límite, contando el actual. `nil` sin fecha límite;
    /// 0 si ya pasó.
    public let mesesRestantes: Int?

    public var id: UUID { meta.id }
    public var falta: Decimal { max(0, meta.objetivo - ahorrado) }
    public var conseguida: Bool { ahorrado >= meta.objetivo }

    /// Ahorrado / objetivo (0,4 = 40 %), con 4 decimales, sin pasar de 1.
    public var fraccion: Decimal {
        guard meta.objetivo > 0 else { return 1 }
        return min(1, max(0, Cartera.redondear(ahorrado / meta.objetivo, decimales: 4)))
    }

    /// Lo que hay que apartar cada mes para llegar a tiempo, redondeado al céntimo hacia arriba.
    public var aportacionMensual: Decimal? {
        guard !conseguida, let meses = mesesRestantes, meses > 0 else { return nil }
        var valor = falta / Decimal(meses)
        var redondeado = Decimal()
        NSDecimalRound(&redondeado, &valor, 2, .up)
        return redondeado
    }
}

/// Cuántos meses de gasto cubre el fondo de emergencia (PRD, AHO-2).
public struct FondoDeEmergencia: Equatable, Sendable {
    public let saldo: Decimal
    /// Gasto medio al mes de los meses anteriores. `nil` si aún no hay ningún mes completo.
    public let gastoMensual: Decimal?
    /// Con cuántos meses se ha calculado la media.
    public let mesesDeMedia: Int
    public let objetivoMeses: Int

    /// Meses de gasto que cubre, con un decimal.
    public var mesesCubiertos: Decimal? {
        guard let gastoMensual, gastoMensual > 0 else { return nil }
        return Cartera.redondear(saldo / gastoMensual, decimales: 1)
    }

    /// El fondo que hace falta: `objetivoMeses` meses de gasto.
    public var objetivo: Decimal? { gastoMensual.map { $0 * Decimal(objetivoMeses) } }
    public var falta: Decimal? { objetivo.map { max(0, $0 - saldo) } }
    public var suficiente: Bool? { objetivo.map { saldo >= $0 } }
}

public enum Ahorro {

    /// Las cuentas que se pueden elegir para una meta: una cuenta lleva una sola meta (Flujo),
    /// así que las que ya tienen la suya no se ofrecen. `editando` es la meta que se está
    /// cambiando: su cuenta sigue en la lista. Ni archivadas ni compartidas.
    public static func cuentasLibres(_ cuentas: [Cuenta], metas: [Meta], editando: UUID? = nil) -> [Cuenta] {
        let ocupadas = Set(metas.filter { $0.id != editando }.compactMap(\.cuentaID))
        return cuentas.filter { !$0.archivada && !$0.compartida && !ocupadas.contains($0.id) }
    }

    public static func progreso(
        de meta: Meta, ahorrado: Decimal, hoy: Date, calendario: Calendar = .madrid
    ) -> ProgresoMeta {
        let meses = meta.fechaLimite.map { limite -> Int in
            let actual = Mes(contiene: hoy, calendario: calendario)
            let final = Mes(contiene: limite, calendario: calendario)
            guard final >= actual else { return 0 }
            return (final.año - actual.año) * 12 + (final.numero - actual.numero) + 1
        }
        return ProgresoMeta(meta: meta, ahorrado: ahorrado, mesesRestantes: meses)
    }

    /// El fondo de emergencia frente al gasto medio de los últimos meses enteros con datos (como
    /// mucho `meses`; el primero no cuenta si está a medias, `MesesEnteros`). Pasa solo lo personal.
    public static func fondoDeEmergencia(
        saldo: Decimal,
        movimientos: [Movimiento],
        categorias: [Categoria],
        hoy: Date,
        objetivoMeses: Int = 6,
        meses: Int = 6,
        calendario: Calendar = .madrid
    ) -> FondoDeEmergencia {
        let anteriores = MesesEnteros.anteriores(
            a: Mes(contiene: hoy, calendario: calendario), primerDato: movimientos.map(\.fecha).min(),
            maximo: meses, calendario: calendario)
        let gasto: Decimal? = anteriores.isEmpty ? nil : Dinero.redondear(
            anteriores.reduce(Decimal(0)) { total, mes in
                total + CalculadoraDelMes.resumen(
                    de: mes, movimientos: movimientos, categorias: categorias, calendario: calendario).gastos
            } / Decimal(anteriores.count))
        return FondoDeEmergencia(
            saldo: saldo, gastoMensual: gasto, mesesDeMedia: anteriores.count, objetivoMeses: objetivoMeses)
    }
}
