import Foundation

public enum Periodicidad: String, Codable, Sendable, CaseIterable {
    case semanal, mensual, bimestral, trimestral, semestral, anual

    /// Días entre dos cargos que se aceptan para esta periodicidad.
    var intervalo: ClosedRange<Int> {
        switch self {
        case .semanal: 5...9
        case .mensual: 26...35
        case .bimestral: 55...66
        case .trimestral: 84...97
        case .semestral: 175...190
        case .anual: 350...380
        }
    }

    /// Cada cuántos meses se repite; `nil` en lo semanal.
    public var meses: Int? {
        switch self {
        case .semanal: nil
        case .mensual: 1
        case .bimestral: 2
        case .trimestral: 3
        case .semestral: 6
        case .anual: 12
        }
    }

    /// Cuánto puede variar el importe respecto al habitual. Los recibos mensuales (la luz)
    /// varían; lo semanal suele ser la compra, que no es un recibo, y se exige casi fijo.
    var tolerancia: Decimal {
        self == .semanal ? Decimal(string: "0.10")! : Decimal(string: "0.35")!
    }
}

/// Un cargo o un ingreso que se repite: recibo, suscripción, nómina, intereses... (PRD, CAP-5).
public struct Recurrente: Identifiable, Equatable, Sendable {
    /// Comercio normalizado, la clave del grupo.
    public let clave: String
    /// Nombre para mostrar (el del último movimiento).
    public let comercio: String
    /// Importe habitual (la mediana), con su signo.
    public let importe: Decimal
    public let periodicidad: Periodicidad
    public let ocurrencias: Int
    public let ultimaFecha: Date
    public let proximaFecha: Date
    public let categoriaID: UUID?
    public let cuentaID: UUID?
    /// Los movimientos que forman la serie, del más antiguo al más reciente.
    public let movimientos: [UUID]
    /// Lo que distingue a esta serie de otra del mismo comercio y periodicidad (su importe);
    /// `nil` si es la única.
    public internal(set) var variante: String?
    /// El identificador con el que se detectó (o `manual·…` si lo añadió el usuario). Lo llevan
    /// los que el usuario ha corregido o añadido: si no, al cambiarle el importe o la
    /// periodicidad cambiaría de identificador y la corrección dejaría de ser suya.
    public internal(set) var idFijo: String?

    public var id: String {
        if let idFijo { return idFijo }
        let base = "\(clave)·\(importe > 0 ? "+" : "-")·\(periodicidad.rawValue)"
        return variante.map { "\(base)·\($0)" } ?? base
    }

    /// Lo añadió el usuario a mano: no sale de ninguna serie de transacciones.
    public var esManual: Bool { movimientos.isEmpty && idFijo != nil }
    public var esIngreso: Bool { importe > 0 }

    /// Lo que supone al mes, con su signo: lo semanal × 52 / 12 y lo demás entre sus meses.
    public var alMes: Decimal {
        guard let meses = periodicidad.meses else { return Dinero.redondear(importe * 52 / 12) }
        return meses == 1 ? importe : Dinero.redondear(importe / Decimal(meses))
    }
}

/// Los recurrentes como se ven en la pantalla «Pagos recurrentes»: suscripciones, recibos y
/// otros pagos, e ingresos, cada grupo por fecha del próximo cargo.
public struct GruposDeRecurrentes: Equatable, Sendable {
    public let suscripciones: [Recurrente]
    public let recibos: [Recurrente]
    public let ingresos: [Recurrente]

    /// Lo que suman al mes las suscripciones y los recibos, en positivo.
    public var pagosAlMes: Decimal {
        -(suscripciones + recibos).reduce(Decimal(0)) { $0 + $1.alMes }
    }

    public var estaVacio: Bool { suscripciones.isEmpty && recibos.isEmpty && ingresos.isEmpty }
}

/// Detecta los recurrentes: tres o más movimientos del mismo comercio, con importe parecido
/// y periodicidad regular, que no hayan dejado de llegar.
///
/// No cuenta las compras en tienda (Apple Pay, tickets): ir al súper cada semana es un hábito,
/// no un recibo. Tampoco las transferencias entre cuentas propias ni lo que no tiene nombre.
///
/// Un comercio puede cobrar varias cosas (dos suscripciones de la misma tienda de aplicaciones).
/// Si sus movimientos juntos no forman una serie, se prueban por separado los que tienen el
/// mismo importe y, si hace falta, los del mismo importe que caen en los mismos días del mes.
public enum DetectorDeRecurrentes {

    /// Un movimiento con su día ya calculado: restar días entre cargos no pregunta al calendario.
    struct Cargo {
        let movimiento: Movimiento
        /// Días desde el 1 de enero de 1970, en la hora local.
        let dia: Int
    }

    /// Los movimientos que pueden formar series, agrupados por comercio y signo. No depende del
    /// día de hoy: quien necesita los recurrentes en dos fechas (el resumen del mes) agrupa una
    /// sola vez.
    struct Agrupados {
        let grupos: [[Cargo]]
    }

    public static func detectar(
        en movimientos: [Movimiento], hoy: Date, minimo: Int = 3, calendario: Calendar = .madrid
    ) -> [Recurrente] {
        detectar(en: agrupar(movimientos, calendario: calendario), hoy: hoy, minimo: minimo, calendario: calendario)
    }

    static func agrupar(_ movimientos: [Movimiento], calendario: Calendar = .madrid) -> Agrupados {
        // Pagos e ingresos por separado, cada uno por comercio. La clave de cada nombre se
        // calcula una vez: limpiar y plegar 20.000 conceptos tarda.
        var pagos: [String: [Cargo]] = [:]
        var ingresos: [String: [Cargo]] = [:]
        var claves: [String: String] = [:]
        for movimiento in movimientos {
            guard !movimiento.esTransferencia, movimiento.importe != 0,
                  movimiento.origen != .applePay, movimiento.origen != .ticket
            else { continue }
            let nombre = movimiento.comercio.isEmpty ? movimiento.conceptoOriginal : movimiento.comercio
            let clave: String
            if let guardada = claves[nombre] {
                clave = guardada
            } else {
                clave = self.clave(de: movimiento)
                claves[nombre] = clave
            }
            guard !clave.isEmpty else { continue }
            let cargo = Cargo(movimiento: movimiento, dia: FechaBancaria.numeroDeDia(movimiento.fecha, calendario: calendario))
            if movimiento.importe > 0 {
                ingresos[clave, default: []].append(cargo)
            } else {
                pagos[clave, default: []].append(cargo)
            }
        }
        return Agrupados(grupos: Array(pagos.values) + Array(ingresos.values))
    }

    static func detectar(
        en agrupados: Agrupados, hoy: Date, minimo: Int = 3, calendario: Calendar = .madrid
    ) -> [Recurrente] {
        let diaDeHoy = FechaBancaria.numeroDeDia(hoy, calendario: calendario)

        func serie(_ grupo: [Cargo], mismoImporte: Bool) -> Recurrente? {
            recurrente(grupo, mismoImporte: mismoImporte, hoy: hoy, diaDeHoy: diaDeHoy, minimo: minimo, calendario: calendario)
        }
        func porDias(_ grupo: [Cargo]) -> [Recurrente] {
            let partes = partir(porDiaDelMes: grupo)
            return partes.count > 1 ? partes.compactMap { serie($0, mismoImporte: true) } : []
        }

        var encontrados: [Recurrente] = []
        for completo in agrupados.grupos where completo.count >= minimo {
            // Solo lo ocurrido hasta hoy.
            let grupo = completo.filter { $0.movimiento.fecha <= hoy }
            guard grupo.count >= minimo else { continue }
            if let entero = serie(grupo, mismoImporte: false) {
                encontrados.append(entero)
                continue
            }
            let partes = partir(porImporte: grupo)
            if partes.count > 1 {
                for parte in partes where parte.count >= minimo {
                    if let uno = serie(parte, mismoImporte: true) {
                        encontrados.append(uno)
                    } else {
                        encontrados += porDias(parte)
                    }
                }
            } else {
                encontrados += porDias(grupo)
            }
        }

        // Dos series del mismo comercio y periodicidad se distinguen por su importe (y, si
        // también coincide, por su día), para que cada una tenga su propio identificador.
        let repetidos = Dictionary(grouping: encontrados, by: \.id).filter { $0.value.count > 1 }
        if !repetidos.isEmpty {
            encontrados = encontrados.map { recurrente in
                guard let iguales = repetidos[recurrente.id] else { return recurrente }
                var distinto = recurrente
                let importe = "\(abs(recurrente.importe))"
                let mismoImporte = iguales.filter { $0.importe == recurrente.importe }.count > 1
                let dia = calendario.component(.day, from: recurrente.ultimaFecha)
                distinto.variante = mismoImporte ? "\(importe)·\(dia)" : importe
                return distinto
            }
        }
        return encontrados.sorted { ($0.proximaFecha, $0.clave, $0.id) < ($1.proximaFecha, $1.clave, $1.id) }
    }

    /// La serie que forman unos movimientos del mismo comercio, si la forman. Con `mismoImporte`
    /// (un trozo de lo que cobra un comercio) todos los importes tienen que ser casi iguales.
    private static func recurrente(
        _ grupo: [Cargo], mismoImporte: Bool, hoy: Date, diaDeHoy: Int, minimo: Int, calendario: Calendar
    ) -> Recurrente? {
        guard grupo.count >= minimo else { return nil }
        let ordenados = grupo.sorted { $0.movimiento.fecha < $1.movimiento.fecha }
        var intervalos: [Int] = []
        intervalos.reserveCapacity(ordenados.count - 1)
        for indice in 1..<ordenados.count {
            intervalos.append(ordenados[indice].dia - ordenados[indice - 1].dia)
        }
        guard let periodicidad = Periodicidad.allCases.first(where: { cumple(intervalos, $0) }),
              let ultimo = ordenados.last?.movimiento, let ultimoDia = ordenados.last?.dia
        else { return nil }

        // Si ha pasado más de dos periodos sin cargo, se dio de baja.
        guard diaDeHoy - ultimoDia <= 2 * periodicidad.intervalo.upperBound else { return nil }

        let habitual = mediana(ordenados.map(\.movimiento.importe))
        if mismoImporte {
            let margen = margenDelMismoImporte(abs(habitual))
            guard ordenados.allSatisfy({ abs($0.movimiento.importe - habitual) <= margen }) else { return nil }
        } else {
            let margen = max(abs(habitual) * periodicidad.tolerancia, 1)
            let parecidos = ordenados.filter { abs($0.movimiento.importe - habitual) <= margen }.count
            guard parecidos >= ordenados.count - ordenados.count / 6 else { return nil }
        }

        return Recurrente(
            clave: clave(de: ultimo),
            comercio: ultimo.comercio.isEmpty ? NormalizadorDeComercios.limpiar(ultimo.conceptoOriginal) : ultimo.comercio,
            importe: habitual,
            periodicidad: periodicidad,
            ocurrencias: ordenados.count,
            ultimaFecha: ultimo.fecha,
            proximaFecha: proxima(tras: ordenados.map(\.movimiento.fecha), periodicidad, hoy: hoy, calendario: calendario),
            categoriaID: masFrecuente(ordenados.compactMap(\.movimiento.categoriaID)),
            cuentaID: masFrecuente(ordenados.compactMap(\.movimiento.cuentaID)),
            movimientos: ordenados.map(\.movimiento.id))
    }

    /// Cuánto pueden diferir dos cargos para contar como «el mismo importe»: un 5 %.
    private static func margenDelMismoImporte(_ importe: Decimal) -> Decimal {
        max(importe * Decimal(string: "0.05")!, Decimal(string: "0.05")!)
    }

    /// Los movimientos de un comercio, separados por importe: cada trozo, los que no se alejan
    /// más de un 5 % del más pequeño.
    private static func partir(porImporte grupo: [Cargo]) -> [[Cargo]] {
        var partes: [[Cargo]] = []
        var base = Decimal(0)
        for cargo in grupo.sorted(by: { abs($0.movimiento.importe) < abs($1.movimiento.importe) }) {
            let importe = abs(cargo.movimiento.importe)
            if partes.isEmpty || importe > base + margenDelMismoImporte(base) {
                partes.append([cargo])
                base = importe
            } else {
                partes[partes.count - 1].append(cargo)
            }
        }
        return partes
    }

    /// Los movimientos separados por la zona del mes en la que caen (el 5 y el 20, por ejemplo):
    /// se corta donde hay más de una semana sin ninguno. El final y el principio del mes son la
    /// misma zona (un cargo del 31 y otro del 1).
    private static func partir(porDiaDelMes grupo: [Cargo]) -> [[Cargo]] {
        let conDia = grupo
            .map { (dia: FechaBancaria.diaDelMes(delDiaNumero: $0.dia), cargo: $0) }
            .sorted { $0.dia < $1.dia }
        var partes: [[Cargo]] = []
        var anterior: Int?
        for elemento in conDia {
            if let anterior, elemento.dia - anterior <= 7 {
                partes[partes.count - 1].append(elemento.cargo)
            } else {
                partes.append([elemento.cargo])
            }
            anterior = elemento.dia
        }
        if partes.count > 1, let primero = conDia.first?.dia, let ultimo = conDia.last?.dia, primero + 31 - ultimo <= 7 {
            partes[0] += partes.removeLast()
        }
        return partes
    }

    /// Los que se cobran (o llegan) entre hoy y dentro de `dias` días: para avisar antes.
    public static func proximos(
        _ recurrentes: [Recurrente], hoy: Date, dias: Int = 3, calendario: Calendar = .madrid
    ) -> [Recurrente] {
        let inicio = calendario.startOfDay(for: hoy)
        guard let fin = calendario.date(byAdding: .day, value: dias + 1, to: inicio) else { return [] }
        return recurrentes.filter { $0.proximaFecha >= inicio && $0.proximaFecha < fin }
    }

    /// Separa las suscripciones (categoría «Suscripciones» o una subcategoría suya) del resto de
    /// pagos y de los ingresos.
    public static func agrupar(_ recurrentes: [Recurrente], categorias: [Categoria]) -> GruposDeRecurrentes {
        let suscripciones = Set(categorias.filter { Texto.plegado($0.nombre) == "suscripciones" }.map(\.id))
        let padres = Dictionary(categorias.compactMap { c in c.padreID.map { (c.id, $0) } }, uniquingKeysWith: { a, _ in a })
        func esSuscripcion(_ recurrente: Recurrente) -> Bool {
            guard let id = recurrente.categoriaID else { return false }
            return suscripciones.contains(id) || padres[id].map { suscripciones.contains($0) } == true
        }
        let pagos = recurrentes.filter { !$0.esIngreso }
        return GruposDeRecurrentes(
            suscripciones: pagos.filter(esSuscripcion),
            recibos: pagos.filter { !esSuscripcion($0) },
            ingresos: recurrentes.filter(\.esIngreso))
    }

    /// Texto del aviso antes de un pago: «Netflix te cobrará 12,99 € pasado mañana.»
    public static func textoAviso(_ recurrente: Recurrente, diasAntes: Int, conImporte: Bool = true) -> String {
        let cuando = switch diasAntes {
        case ...0: "hoy"
        case 1: "mañana"
        case 2: "pasado mañana"
        default: "dentro de \(diasAntes) días"
        }
        guard conImporte else { return "\(recurrente.comercio) te cobrará \(cuando)." }
        return "\(recurrente.comercio) te cobrará \(Dinero.formatear(-recurrente.importe)) \(cuando)."
    }

    /// Al menos tres de cada cuatro intervalos dentro del periodo.
    private static func cumple(_ intervalos: [Int], _ periodicidad: Periodicidad) -> Bool {
        guard !intervalos.isEmpty else { return false }
        let dentro = intervalos.filter { periodicidad.intervalo.contains($0) }.count
        return dentro * 4 >= intervalos.count * 3
    }

    /// La próxima fecha esperada, de hoy en adelante.
    ///
    /// Lo mensual (y sus múltiplos) cae en el día del mes habitual de la serie, o en el último
    /// día si siempre se cobra a fin de mes: tras el 30 de noviembre toca el 31 de diciembre, no
    /// el 30. Si la fecha esperada ya pasó sin que llegara el cargo (se retrasa, o el extracto
    /// aún no está importado), se da la siguiente: una fecha pasada no sirve para avisar.
    private static func proxima(
        tras fechas: [Date], _ periodicidad: Periodicidad, hoy: Date, calendario: Calendar
    ) -> Date {
        guard let ultima = fechas.last else { return hoy }
        let inicioDeHoy = calendario.startOfDay(for: hoy)

        guard let meses = periodicidad.meses else {
            var siguiente = ultima
            for _ in 0..<1_000 {
                guard let fecha = calendario.date(byAdding: .day, value: 7, to: siguiente) else { break }
                siguiente = fecha
                if siguiente >= inicioDeHoy { break }
            }
            return siguiente
        }

        func diasDelMes(_ mes: Mes) -> Int {
            calendario.range(of: .day, in: .month, for: mes.inicio(calendario: calendario))?.count ?? 28
        }
        let dias = fechas.map { calendario.component(.day, from: $0) }
        let aFinDeMes = fechas.allSatisfy { fecha in
            calendario.component(.day, from: fecha) == diasDelMes(Mes(contiene: fecha, calendario: calendario))
        }
        // El día más repetido; si empatan, el del último cargo.
        let veces = Dictionary(dias.map { ($0, 1) }, uniquingKeysWith: +)
        let ultimoDia = dias.last ?? 1
        let habitual = veces.max { a, b in
            a.value != b.value ? a.value < b.value : (b.key == ultimoDia && a.key != ultimoDia)
        }?.key ?? ultimoDia
        let hora = calendario.dateComponents([.hour, .minute], from: ultima)

        var mes = Mes(contiene: ultima, calendario: calendario)
        var siguiente = ultima
        for _ in 0..<1_000 {
            mes = mes.desplazado(meses)
            let dia = aFinDeMes ? diasDelMes(mes) : min(habitual, diasDelMes(mes))
            guard let fecha = calendario.date(from: DateComponents(
                year: mes.año, month: mes.numero, day: dia, hour: hora.hour, minute: hora.minute))
            else { break }
            siguiente = fecha
            if siguiente >= inicioDeHoy { break }
        }
        return siguiente
    }

    static func clave(de movimiento: Movimiento) -> String {
        let nombre = movimiento.comercio.isEmpty ? movimiento.conceptoOriginal : movimiento.comercio
        return Texto.plegado(NormalizadorDeComercios.limpiar(nombre))
    }

    private static func mediana(_ valores: [Decimal]) -> Decimal {
        let ordenados = valores.sorted()
        let mitad = ordenados.count / 2
        if ordenados.count % 2 == 1 { return ordenados[mitad] }
        return Dinero.redondear((ordenados[mitad - 1] + ordenados[mitad]) / 2)
    }

    private static func masFrecuente(_ ids: [UUID]) -> UUID? {
        let cuentas = Dictionary(ids.map { ($0, 1) }, uniquingKeysWith: +)
        return cuentas.max { a, b in (a.value, a.key.uuidString) < (b.value, b.key.uuidString) }?.key
    }
}
