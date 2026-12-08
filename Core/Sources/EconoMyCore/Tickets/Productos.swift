import Foundation

/// Clasifica un producto del ticket por palabras clave. Lo que no encaja en ningún tipo
/// se considera alimentación, que es lo más habitual en un supermercado.
public enum ClasificadorDeProductos {

    /// Orden importante: se comprueba de arriba abajo ("COPAS DE VINO" es hogar, no bebida).
    private static let palabras: [(TipoDeProducto, [String])] = [
        // Sin tildes ni eñes: las descripciones se comparan plegadas ("PAÑAL" → "PANAL").
        (.bebe, ["BEBE", "PANAL", "PANALES", "POTITO", "BIBERON"]),
        (.mascotas, ["PERRO", "GATO", "PIENSO", "MASCOTA", "ARENA GATO"]),
        (.limpiezaYHogar, [
            "FAIRY", "LEJIA", "DETERGENTE", "SUAVIZANTE", "LAVAVAJILLAS", "FRIEGASUELOS", "ESTROPAJO",
            "BAYETA", "PAPEL COCINA", "PAPEL HIGIENICO", "BOLSA BASURA", "LIMPIADOR", "AMONIACO",
            "COPAS", "VASOS", "PLATOS", "SARTEN", "PILAS", "BOMBILLA", "ALUMINIO", "FILM",
        ]),
        (.higieneYBelleza, [
            "CHAMPU", "MASCARILLA", "ACONDICIONADOR", "GEL", "DESODORANTE", "PASTA DIENTES", "DENTIFRICO",
            "CEPILLO", "COLONIA", "CREMA CORPORAL", "CREMA FACIAL", "PROTECTOR SOLAR", "MAQUILLAJE",
            "COMPRESAS", "TAMPONES", "MAQUINILLA", "ELVIVE", "H&S", "TOALLITAS",
        ]),
        (.bebidas, [
            "COCA", "COLA", "FANTA", "AQUARIUS", "NESTEA", "MONSTER", "ENERG", "REDBULL", "AGUA",
            "DEHESA", "BEZOYA", "LANJARON", "FONT VELLA", "ZUMO", "NECTAR", "CERVEZA", "VINO",
            "REFRESCO", "TONICA", "GASEOSA",
        ]),
    ]

    public static func tipo(de descripcion: String) -> TipoDeProducto {
        let texto = " " + palabrasDe(descripcion).joined(separator: " ") + " "
        for (tipo, claves) in palabras where claves.contains(where: { texto.contains(" \($0) ") }) {
            return tipo
        }
        return .alimentacion
    }

    /// Palabras en mayúsculas y sin tildes: "GEL.DUCHA Avena" → ["GEL", "DUCHA", "AVENA"].
    static func palabrasDe(_ texto: String) -> [String] {
        texto
            .folding(options: [.diacriticInsensitive], locale: Locale(identifier: "es_ES"))
            .uppercased()
            .split { !($0.isLetter || $0.isNumber || $0 == "&") }
            .map(String.init)
    }
}

/// Lo que se ha comprado de un producto en un conjunto de tickets.
public struct ResumenProducto: Identifiable, Equatable, Sendable {
    public let clave: String
    public let nombre: String
    public let comercio: String
    /// En cuántas compras aparece.
    public let compras: Int
    /// Unidades (o kilos) en total.
    public let cantidad: Decimal
    public let unidad: Unidad
    public let gasto: Decimal
    public var id: String { clave }
}

public enum AnalisisDeProductos {

    /// Clave para agrupar el mismo producto entre tickets: comercio + descripción normalizada.
    public static func clave(_ descripcion: String, comercio: String) -> String {
        Texto.plegado(comercio) + "|" + ClasificadorDeProductos.palabrasDe(descripcion).joined(separator: " ")
    }

    /// "LECHE ENTERA 1L" → "Leche Entera 1L"
    public static func nombre(_ descripcion: String) -> String {
        descripcion
            .split(whereSeparator: \.isWhitespace)
            .map { palabra in
                palabra.contains(where: \.isNumber)
                    ? palabra.uppercased()
                    : palabra.prefix(1).uppercased() + palabra.dropFirst().lowercased()
            }
            .joined(separator: " ")
    }

    /// Productos de mayor a menor gasto.
    public static func productos(de tickets: [Ticket]) -> [ResumenProducto] {
        var acumulado: [String: (nombre: String, comercio: String, compras: Int, cantidad: Decimal, unidad: Unidad, gasto: Decimal)] = [:]
        for ticket in tickets {
            var vistosEnEsteTicket = Set<String>()
            for linea in ticket.lineas {
                let clave = clave(linea.descripcion, comercio: ticket.comercio)
                var actual = acumulado[clave] ?? (nombre(linea.descripcion), ticket.comercio, 0, 0, linea.unidad, 0)
                if vistosEnEsteTicket.insert(clave).inserted { actual.compras += 1 }
                actual.cantidad += linea.cantidad
                actual.gasto += linea.importe
                acumulado[clave] = actual
            }
        }
        return acumulado
            .map { ResumenProducto(
                clave: $0.key, nombre: $0.value.nombre, comercio: $0.value.comercio, compras: $0.value.compras,
                cantidad: $0.value.cantidad, unidad: $0.value.unidad, gasto: $0.value.gasto) }
            .sorted { ($0.gasto, $0.compras) > ($1.gasto, $1.compras) }
    }

    /// Gasto por tipo de producto. Los cupones globales se reparten en proporción y, en cada
    /// ticket, el reparto se hace en céntimos enteros (el resto, a quien más le sobra): las
    /// partes de un ticket suman exactamente lo que se pagó, sin tolerancia. Redondear cada
    /// parte por su cuenta sumaba 9,01 en un ticket de 9,00 con tres productos de 3,34, 3,33 y 3,33.
    public static func gastoPorTipo(de tickets: [Ticket]) -> [GastoPorTipo] {
        var porTipo: [TipoDeProducto: Decimal] = [:]
        for ticket in tickets {
            let suma = ticket.sumaLineas
            guard suma > 0 else { continue }
            let factor = ticket.total / suma
            var exactas: [TipoDeProducto: Decimal] = [:]
            for linea in ticket.lineas {
                exactas[linea.tipo, default: 0] += linea.importe * factor
            }
            for (tipo, parte) in repartidoEnCentimos(exactas, total: Dinero.redondear(ticket.total)) {
                porTipo[tipo, default: 0] += parte
            }
        }
        return porTipo
            .map { GastoPorTipo(tipo: $0.key, gasto: $0.value) }
            .filter { $0.gasto > 0 }
            .sorted { $0.gasto > $1.gasto }
    }

    /// Las partes exactas (con más de dos decimales) pasadas a céntimos enteros que suman `total`:
    /// cada una baja al céntimo de abajo y los céntimos que faltan van a las de mayor resto.
    /// Con empate, por el nombre del tipo, para que el resultado no dependa del orden del diccionario.
    static func repartidoEnCentimos(_ exactas: [TipoDeProducto: Decimal], total: Decimal) -> [TipoDeProducto: Decimal] {
        func haciaAbajo(_ valor: Decimal) -> Decimal {
            var entrada = valor
            var resultado = Decimal()
            NSDecimalRound(&resultado, &entrada, 0, .down)
            // Con negativos, `.down` puede ir hacia cero; aquí se quiere el entero de abajo.
            return resultado > valor ? resultado - 1 : resultado
        }
        var enteros: [TipoDeProducto: Decimal] = [:]
        var restos: [(tipo: TipoDeProducto, resto: Decimal)] = []
        for (tipo, parte) in exactas {
            let centimos = parte * 100
            let abajo = haciaAbajo(centimos)
            enteros[tipo] = abajo
            restos.append((tipo, centimos - abajo))
        }
        let sumaDeEnteros = enteros.values.reduce(Decimal(0), +)
        var faltan = NSDecimalNumber(decimal: total * 100 - sumaDeEnteros).intValue
        restos.sort { ($0.resto, $1.tipo.rawValue) > ($1.resto, $0.tipo.rawValue) }
        var indice = 0
        while faltan > 0, !restos.isEmpty {
            enteros[restos[indice % restos.count].tipo, default: 0] += 1
            faltan -= 1
            indice += 1
        }
        return enteros.mapValues { $0 / 100 }
    }
}

public struct GastoPorTipo: Identifiable, Equatable, Sendable {
    public let tipo: TipoDeProducto
    public let gasto: Decimal
    public var id: TipoDeProducto { tipo }
}

/// Busca el movimiento que corresponde a un ticket: mismo importe y como mucho un día de diferencia.
public enum EmparejadorDeTickets {

    public static func movimiento(
        para ticket: Ticket, en movimientos: [Movimiento], calendario: Calendar = .madrid
    ) -> Movimiento? {
        guard let fecha = ticket.fecha else { return nil }
        let diaTicket = calendario.startOfDay(for: fecha)
        let candidatos = movimientos.filter { movimiento in
            guard !movimiento.esTransferencia, movimiento.importe == -ticket.total else { return false }
            let dias = calendario.dateComponents([.day], from: diaTicket, to: calendario.startOfDay(for: movimiento.fecha)).day ?? 99
            return abs(dias) <= 1
        }
        let comercio = Texto.plegado(ticket.comercio)
        return candidatos.min { a, b in
            let aCoincide = Texto.plegado(a.comercio).contains(comercio)
            let bCoincide = Texto.plegado(b.comercio).contains(comercio)
            if aCoincide != bCoincide { return aCoincide }
            return abs(a.fecha.timeIntervalSince(fecha)) < abs(b.fecha.timeIntervalSince(fecha))
        }
    }
}
