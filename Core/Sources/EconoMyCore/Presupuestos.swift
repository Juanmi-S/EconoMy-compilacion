import Foundation

/// Límite mensual de gasto de una categoría (PRD, PRE-1). Vale para todos los meses.
public struct Presupuesto: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var categoriaID: UUID
    /// Positivo, en euros al mes.
    public var limite: Decimal
    /// Si avisa al llegar al 80 % y al 100 %.
    public var avisar: Bool

    public init(id: UUID = UUID(), categoriaID: UUID, limite: Decimal, avisar: Bool = true) {
        self.id = id
        self.categoriaID = categoriaID
        self.limite = limite
        self.avisar = avisar
    }
}

extension Presupuesto: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, categoriaID, limite, avisar
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        categoriaID = try c.decode(UUID.self, forKey: .categoriaID)
        limite = try c.decodificarImporte(clave: .limite)
        avisar = try c.decodeIfPresent(Bool.self, forKey: .avisar) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(categoriaID, forKey: .categoriaID)
        try c.codificar(importe: limite, clave: .limite)
        try c.encode(avisar, forKey: .avisar)
    }
}

public enum NivelPresupuesto: String, Sendable {
    /// Menos del 80 %.
    case holgado
    /// Del 80 % al 100 %.
    case cerca
    /// El 100 % o más.
    case agotado
}

/// Cómo va un presupuesto en un mes.
public struct EstadoPresupuesto: Identifiable, Equatable, Sendable {
    public let presupuesto: Presupuesto
    public let mes: Mes
    /// Lo gastado en la categoría y sus subcategorías; las devoluciones lo reducen.
    public let gastado: Decimal
    /// Días que quedan del mes contando hoy. 0 si el mes ya terminó.
    public let diasRestantes: Int

    public init(presupuesto: Presupuesto, mes: Mes, gastado: Decimal, diasRestantes: Int) {
        self.presupuesto = presupuesto
        self.mes = mes
        self.gastado = gastado
        self.diasRestantes = diasRestantes
    }

    public var id: UUID { presupuesto.id }
    public var limite: Decimal { presupuesto.limite }
    /// Negativo si se ha pasado del límite.
    public var restante: Decimal { limite - gastado }

    /// Gastado / límite (0,8 = 80 %), con 4 decimales y redondeado hacia abajo, para la barra
    /// y para ordenar. Si se ha llegado a un umbral lo dice `alcanza(_:)`, que compara importes:
    /// con 999,96 € de 1000 esto redondeado al alza daba 1 y el presupuesto salía agotado sin estarlo.
    public var fraccion: Decimal {
        guard limite > 0 else { return gastado > 0 ? 1 : 0 }
        var valor = gastado / limite
        var redondeado = Decimal()
        NSDecimalRound(&redondeado, &valor, 4, .down)
        return max(redondeado, 0)
    }

    /// ¿Se ha gastado al menos ese tanto por ciento del límite? Compara importes, sin redondear.
    public func alcanza(_ porcentaje: Int) -> Bool {
        guard limite > 0 else { return gastado > 0 }
        return gastado * 100 >= limite * Decimal(porcentaje)
    }

    /// El tanto por ciento gastado, entero y hacia abajo: «99 %» hasta que de verdad se llega
    /// al 100. Es el mayor entero que `alcanza(_:)` da por alcanzado.
    public var porcentaje: Int {
        guard limite > 0 else { return gastado > 0 ? 100 : 0 }
        guard gastado > 0 else { return 0 }
        var valor = gastado * 100 / limite
        var redondeado = Decimal()
        NSDecimalRound(&redondeado, &valor, 0, .plain)
        var entero = NSDecimalNumber(decimal: min(redondeado, 1_000_000)).intValue
        while entero > 0, !alcanza(entero) { entero -= 1 }
        while entero < 1_000_000, alcanza(entero + 1) { entero += 1 }
        return entero
    }

    public var nivel: NivelPresupuesto {
        alcanza(100) ? .agotado : alcanza(80) ? .cerca : .holgado
    }

    /// Lo que se puede gastar cada día hasta fin de mes, en céntimos. `nil` si no queda nada
    /// o el mes ya terminó.
    public var porDia: Decimal? {
        guard restante > 0, diasRestantes > 0 else { return nil }
        return Dinero.redondear(restante / Decimal(diasRestantes))
    }

    /// Cuánto queda, dicho en una frase: «Te quedan 120,00 €». Es lo que se quiere saber de un
    /// presupuesto antes de gastar; el porcentaje solo dice cuánto se lleva.
    public func textoRestante(mesTerminado: Bool = false) -> String {
        if restante < 0 { return "\(Dinero.formatear(-restante)) por encima del límite" }
        if restante == 0 { return "Justo en el límite" }
        let uno = restante == 1
        if mesTerminado { return "\(uno ? "Sobró" : "Sobraron") \(Dinero.formatear(restante))" }
        return "\(uno ? "Te queda" : "Te quedan") \(Dinero.formatear(restante))"
    }
}

/// Un aviso de presupuesto: categoría, mes y umbral (80 o 100).
public struct AvisoPresupuesto: Hashable, Codable, Sendable {
    public let categoriaID: UUID
    public let mes: Mes
    public let umbral: Int

    public init(categoriaID: UUID, mes: Mes, umbral: Int) {
        self.categoriaID = categoriaID
        self.mes = mes
        self.umbral = umbral
    }
}

/// Lo que se gastó de media al mes en una categoría, para proponer un límite.
public struct GastoMedio: Equatable, Sendable {
    public let media: Decimal
    /// Meses completos con los que se calculó.
    public let meses: Int

    public init(media: Decimal, meses: Int) {
        self.media = media
        self.meses = meses
    }
}

/// Qué notificar ahora y qué apuntar como ya avisado.
public struct AvisosPendientes: Equatable, Sendable {
    public let notificar: [AvisoPresupuesto]
    public let marcar: [AvisoPresupuesto]
}

public enum Presupuestos {

    /// El estado de cada presupuesto en un mes. Conviene pasar solo los movimientos
    /// personales (sin cuentas compartidas), como en Inicio y Estadísticas.
    public static func estado(
        de presupuestos: [Presupuesto],
        mes: Mes,
        movimientos: [Movimiento],
        categorias: [Categoria],
        hoy: Date,
        calendario: Calendar = .madrid
    ) -> [EstadoPresupuesto] {
        let deGasto = Clasificador.categoriasDeGasto(categorias)
        let padres = Dictionary(categorias.compactMap { c in c.padreID.map { (c.id, $0) } }, uniquingKeysWith: { a, _ in a })
        // Los límites del mes se calculan una vez (`Mes.contiene` los calcula en cada pregunta).
        let desde = mes.inicio(calendario: calendario)
        let hasta = mes.siguiente.inicio(calendario: calendario)
        let delMes = movimientos.filter { $0.fecha >= desde && $0.fecha < hasta }
        let dias = diasRestantes(de: mes, hoy: hoy, calendario: calendario)

        return presupuestos.map { presupuesto in
            let gastado = delMes.reduce(Decimal(0)) { total, movimiento in
                guard let categoria = movimiento.categoriaID,
                      categoria == presupuesto.categoriaID || padres[categoria] == presupuesto.categoriaID,
                      let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto)
                else { return total }
                return total + aporte
            }
            return EstadoPresupuesto(presupuesto: presupuesto, mes: mes, gastado: gastado, diasRestantes: dias)
        }
    }

    /// Lo gastado de media al mes en la categoría (y sus subcategorías) en los meses anteriores
    /// a `mes`, como mucho `meses` y solo los enteros con datos (`MesesEnteros`).
    /// `nil` si todavía no hay ningún mes entero anterior.
    public static func gastoMedio(
        categoriaID: UUID,
        antesDe mes: Mes,
        movimientos: [Movimiento],
        categorias: [Categoria],
        meses: Int = 6,
        calendario: Calendar = .madrid
    ) -> GastoMedio? {
        let anteriores = MesesEnteros.anteriores(
            a: mes, primerDato: movimientos.map(\.fecha).min(), maximo: meses, calendario: calendario)
        guard !anteriores.isEmpty else { return nil }

        let presupuesto = Presupuesto(categoriaID: categoriaID, limite: 0)
        let total = anteriores.reduce(Decimal(0)) { total, mes in
            let estado = estado(
                de: [presupuesto], mes: mes, movimientos: movimientos, categorias: categorias,
                hoy: mes.inicio(calendario: calendario), calendario: calendario)
            return total + (estado.first?.gastado ?? 0)
        }
        return GastoMedio(media: Dinero.redondear(total / Decimal(anteriores.count)), meses: anteriores.count)
    }

    /// Avisos al llegar al 80 % y al 100 %, una vez por categoría y mes (PRD, PRE-2).
    /// Si de golpe se pasa del 100 %, se avisa solo del 100 % y el del 80 % se da por enviado.
    /// Los presupuestos con los avisos apagados no avisan.
    public static func avisos(para estados: [EstadoPresupuesto], yaEnviados: Set<AvisoPresupuesto>) -> AvisosPendientes {
        var notificar: [AvisoPresupuesto] = []
        var marcar: [AvisoPresupuesto] = []
        for estado in estados where estado.presupuesto.avisar {
            let alcanzados = [80, 100]
                .filter { estado.alcanza($0) }
                .map { AvisoPresupuesto(categoriaID: estado.presupuesto.categoriaID, mes: estado.mes, umbral: $0) }
            let nuevos = alcanzados.filter { !yaEnviados.contains($0) }
            guard let mayor = nuevos.last else { continue }
            notificar.append(mayor)
            marcar += nuevos
        }
        return AvisosPendientes(notificar: notificar, marcar: marcar)
    }

    /// Texto de la notificación, con la voz de la app (clara, precisa, sin culpar).
    public static func texto(
        de aviso: AvisoPresupuesto, estado: EstadoPresupuesto, categoria: String, conImportes: Bool = true
    ) -> String {
        guard conImportes else {
            if aviso.umbral >= 100 { return "\(categoria) ha llegado a su límite de este mes." }
            return "Llevas el \(estado.porcentaje)\u{00A0}% del presupuesto de \(categoria)."
        }
        if aviso.umbral >= 100 {
            return "\(categoria) ha llegado a su límite: llevas \(Dinero.formatear(estado.gastado)) de \(Dinero.formatear(estado.limite)) este mes."
        }
        return "Llevas el \(estado.porcentaje)\u{00A0}% del presupuesto de \(categoria). Te quedan \(Dinero.formatear(estado.restante)) hasta fin de mes."
    }

    static func diasRestantes(de mes: Mes, hoy: Date, calendario: Calendar) -> Int {
        let actual = Mes(contiene: hoy, calendario: calendario)
        let diasDelMes = calendario.range(of: .day, in: .month, for: mes.inicio(calendario: calendario))?.count ?? 30
        if mes < actual { return 0 }
        if actual < mes { return diasDelMes }
        return diasDelMes - calendario.component(.day, from: hoy) + 1
    }
}
