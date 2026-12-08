import Foundation

/// Dónde está, dentro de una copia, lo que no cuadra.
public enum ParteDeCopia: String, Equatable, Sendable, CaseIterable {
    case copia = "la propia copia"
    case cuentas = "las cuentas"
    case categorias = "las categorías"
    case movimientos = "las transacciones"
    case reglas = "las reglas"
    case tickets = "los tickets"
    case presupuestos = "los presupuestos"
    case activos = "los activos"
    case operaciones = "las operaciones de inversión"
    case precios = "los precios"
    case planes = "los planes de inversión"
    case metas = "las metas"
    case lotes = "las importaciones"
    case ajustesRecurrentes = "los pagos recurrentes"
    case ajustes = "los ajustes"
}

/// Por qué una copia no se puede restaurar aunque el archivo se lea bien: lleva algo que la
/// app nunca habría guardado. Lo normal es que el archivo esté dañado o lo hayan tocado.
public enum ProblemaDeCopia: Error, Equatable, Sendable {
    case version(Int)
    case fecha(ParteDeCopia)
    case cantidad(ParteDeCopia)
    case repetido(ParteDeCopia)
    case demasiados(ParteDeCopia)

    /// Dicho para el usuario.
    public var texto: String {
        switch self {
        case .version: "Su número de versión no es válido."
        case .fecha(let parte): "Tiene una fecha imposible en \(parte.rawValue)."
        case .cantidad(let parte): "Tiene una cantidad imposible en \(parte.rawValue)."
        case .repetido(let parte): "Tiene datos repetidos en \(parte.rawValue)."
        case .demasiados(let parte): "Tiene demasiados datos en \(parte.rawValue)."
        }
    }
}

extension CopiaDeSeguridad {
    /// Lo más que puede traer cada lista. Diez años de uso intenso no llegan a la décima parte.
    public static let maximoPorLista = 1_000_000

    /// Comprueba la copia entera antes de restaurarla: restaurar borra lo que hay, así que no
    /// se empieza hasta saber que lo que llega es razonable. Las fechas y las cantidades tienen
    /// que caber en lo que la app acepta (`Cotas`), y no puede haber dos cosas con el mismo
    /// identificador. Lanza `ProblemaDeCopia`.
    public func validar() throws {
        guard versionFormato >= 1 else { throw ProblemaDeCopia.version(versionFormato) }
        try Self.fechas([fecha], .copia)

        try Self.lista(cuentas.map(\.id), .cuentas)
        try Self.fechas(cuentas.map(\.fechaSaldoInicial), .cuentas)
        try Self.cantidades(cuentas.map(\.saldoInicial), .cuentas)
        for porcentaje in cuentas.compactMap(\.porcentajePropio) where porcentaje.isNaN || porcentaje < 0 || porcentaje > 100 {
            throw ProblemaDeCopia.cantidad(.cuentas)
        }

        try Self.lista(categorias.map(\.id), .categorias)

        try Self.lista(movimientos.map(\.id), .movimientos)
        try Self.movimientos(movimientos, .movimientos)

        try Self.lista(reglas.map(\.id), .reglas)

        try Self.lista(tickets.map(\.id), .tickets)
        try Self.fechas(tickets.map(\.creadoEn) + tickets.compactMap(\.ticket.fecha), .tickets)
        for adjunto in tickets {
            let ticket = adjunto.ticket
            guard ticket.lineas.count <= 10_000 else { throw ProblemaDeCopia.demasiados(.tickets) }
            try Self.cantidades([ticket.total, ticket.descuentosGlobales], .tickets)
            try Self.cantidades(ticket.lineas.flatMap { [$0.cantidad, $0.importe, $0.precioUnitario ?? 0] }, .tickets)
        }

        try Self.lista(presupuestos.map(\.id), .presupuestos)
        try Self.cantidades(presupuestos.map(\.limite), .presupuestos)

        try Self.lista(activos.map(\.id), .activos)

        try Self.lista(operaciones.map(\.id), .operaciones)
        try Self.fechas(operaciones.map(\.fecha), .operaciones)
        try Self.cantidades(operaciones.flatMap { [$0.cantidad, $0.precio, $0.gastos] }, .operaciones)

        guard precios.count <= Self.maximoPorLista else { throw ProblemaDeCopia.demasiados(.precios) }
        try Self.fechas(precios.map(\.fecha), .precios)
        try Self.cantidades(precios.map(\.valor), .precios)

        try Self.lista(planes.map(\.id), .planes)
        try Self.fechas(planes.map(\.inicio) + planes.compactMap(\.generadoHasta), .planes)
        try Self.cantidades(planes.map(\.importe), .planes)
        guard planes.allSatisfy({ (1...31).contains($0.dia) }) else { throw ProblemaDeCopia.fecha(.planes) }

        try Self.lista(metas.map(\.id), .metas)
        try Self.fechas(metas.compactMap(\.fechaLimite), .metas)
        try Self.cantidades(metas.map(\.objetivo), .metas)

        try Self.lista(lotes.map(\.id), .lotes)
        try Self.fechas(lotes.map(\.fecha), .lotes)
        for lote in lotes {
            guard lote.anteriores.count <= Self.maximoPorLista else { throw ProblemaDeCopia.demasiados(.lotes) }
            try Self.movimientos(lote.anteriores, .lotes)
        }

        try Self.lista(ajustesRecurrentes.map(\.id), .ajustesRecurrentes)
        try Self.fechas(
            ajustesRecurrentes.map(\.creadoEn) + ajustesRecurrentes.compactMap(\.proximaFecha), .ajustesRecurrentes)
        try Self.cantidades(ajustesRecurrentes.compactMap(\.importe), .ajustesRecurrentes)

        // Los ajustes no se validan aquí: no son esenciales y un ajuste raro no puede dejar sin
        // restaurar una copia entera. Se sanean al aplicarlos (`AjustesDeLaApp.saneados`).
    }

    /// Una lista de identificadores: ni demasiados ni repetidos.
    private static func lista(_ ids: [UUID], _ parte: ParteDeCopia) throws {
        guard ids.count <= maximoPorLista else { throw ProblemaDeCopia.demasiados(parte) }
        guard Set(ids).count == ids.count else { throw ProblemaDeCopia.repetido(parte) }
    }

    private static func fechas(_ fechas: [Date], _ parte: ParteDeCopia) throws {
        guard fechas.allSatisfy(Cotas.admite(fecha:)) else { throw ProblemaDeCopia.fecha(parte) }
    }

    private static func cantidades(_ cantidades: [Decimal], _ parte: ParteDeCopia) throws {
        guard cantidades.allSatisfy(Cotas.admite(importe:)) else { throw ProblemaDeCopia.cantidad(parte) }
    }

    private static func movimientos(_ movimientos: [Movimiento], _ parte: ParteDeCopia) throws {
        try fechas(movimientos.map(\.fecha) + movimientos.compactMap(\.banco?.fecha), parte)
        try cantidades(movimientos.map(\.importe) + movimientos.compactMap(\.banco?.importe), parte)
    }
}
