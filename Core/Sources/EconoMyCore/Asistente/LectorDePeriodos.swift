import Foundation

/// Lee los periodos de una pregunta en español con reglas fijas, sin modelo: «octubre de
/// 2025», «la semana pasada», «en Navidad», «del 1 al 15 de noviembre», «mi media»... Las
/// fechas las pone siempre el código, así que no dependen de que Apple Intelligence acierte.
public enum LectorDePeriodos {

    /// Cómo se dijo, para guardar las preguntas de siempre («este mes», «octubre») igual que antes.
    public enum Forma: Equatable, Sendable {
        case mesActual, mesPasado, mesPorNombre(Int), añoEnCurso, otra
    }

    public struct Lectura: Equatable, Sendable {
        public let periodo: Periodo
        public let forma: Forma
        /// Las palabras que, leídas solas otro día, vuelven a dar este periodo contado desde
        /// ese día: «ayer», «semana pasada», «octubre con el mes anterior».
        public let dicho: String?
        /// Qué palabras de la pregunta ocupa (posiciones en `palabras(de:)`).
        public let palabras: Range<Int>
    }

    /// Los periodos en el orden en que aparecen. Los relativos («el mes anterior», «el mismo
    /// mes del año pasado», «mi media») se cuentan desde el periodo nombrado antes, si lo hay.
    public static func leer(_ texto: String, hoy: Date, calendario: Calendar = .madrid) -> [Lectura] {
        var lector = Lector(palabras: palabras(de: texto), reloj: RelojDePeriodos(hoy: hoy, calendario: calendario))
        return lector.leerTodo()
    }

    static func palabras(de texto: String) -> [String] {
        Texto.plegado(sinSignos(texto)).split(separator: " ").map(String.init)
    }

    /// El texto con los signos de puntuación cambiados por espacios.
    static func sinSignos(_ texto: String) -> String {
        texto.map { "¿?¡!,.;:«»\"'()".contains($0) ? " " : String($0) }.joined()
    }
}

private struct Lector {
    typealias Resultado = (periodo: Periodo, forma: LectorDePeriodos.Forma, usadas: Int)

    /// Lo que dice el año tras un mes, una estación o una fiesta.
    enum Año {
        case explicito(Int)
        /// «del año pasado» (1), «de hace dos años» (2).
        case atras(Int)
        case actual
        /// «pasado», «anterior»: la vez anterior a la más reciente.
        case anteriorInstancia
    }

    let p: [String]
    let reloj: RelojDePeriodos
    var lecturas: [LectorDePeriodos.Lectura] = []

    init(palabras: [String], reloj: RelojDePeriodos) {
        p = palabras
        self.reloj = reloj
    }

    /// `conDicho` guarda con cada periodo las palabras que lo nombran.
    mutating func leerTodo(conDicho: Bool = true) -> [LectorDePeriodos.Lectura] {
        var i = 0
        var primera: Int?
        while i < p.count {
            if let resultado = leer(en: i) {
                let fin = min(i + max(resultado.usadas, 1), p.count)
                let dicho = conDicho ? comoSeDijo(resultado.periodo, desde: i, hasta: fin, primera: primera) : nil
                lecturas.append(LectorDePeriodos.Lectura(
                    periodo: resultado.periodo, forma: resultado.forma, dicho: dicho, palabras: i..<fin))
                primera = primera ?? i
                i = fin
            } else {
                i += 1
            }
        }
        return lecturas
    }

    /// Las palabras que, leídas solas, dan otra vez `periodo`: las suyas o, si se cuenta desde
    /// un periodo nombrado antes («el mes anterior», «mi media»), desde aquel.
    func comoSeDijo(_ periodo: Periodo, desde: Int, hasta: Int, primera: Int?) -> String? {
        var inicios = [desde]
        if let primera, hasta - primera <= 60 { inicios.append(primera) }
        for inicio in inicios {
            var lector = Lector(palabras: Array(p[inicio..<hasta]), reloj: reloj)
            if lector.leerTodo(conDicho: false).last?.periodo == periodo {
                return p[inicio..<hasta].joined(separator: " ")
            }
        }
        return nil
    }

    /// Cada forma de nombrar un periodo, de la más concreta a la más general.
    func leer(en j: Int) -> Resultado? {
        let formas: [(Int) -> Resultado?] = [
            leerMedia, leerRangoDeDias, leerRangoDeMeses, leerDesde, leerFecha, leerDiaSuelto, leerDiaDeLaSemana,
            leerDias, leerParteDelMes, leerSemanas, leerMismo, leerHace, leerUltimos, leerLoQueViene, leerEste,
            leerMesPasado, leerTrimestre,
            leerTemporada, leerFiesta, leerAño, leerMes,
        ]
        for forma in formas {
            if let resultado = forma(j) { return resultado }
        }
        return nil
    }

    // MARK: Palabras

    var referencia: Periodo? { lecturas.last?.periodo }
    var mesActual: Mes { reloj.mesActual }
    var añoActual: Int { reloj.mesActual.año }
    var hoy: Date { reloj.hoy }

    func w(_ j: Int) -> String? { j >= 0 && j < p.count ? p[j] : nil }
    func es(_ j: Int, _ opciones: String...) -> Bool { w(j).map { opciones.contains($0) } ?? false }
    func sigue(_ j: Int, _ palabras: [String]) -> Bool {
        palabras.enumerated().allSatisfy { w(j + $0.offset) == $0.element }
    }

    static let numeros: [String: Int] = [
        "un": 1, "uno": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7,
        "ocho": 8, "nueve": 9, "diez": 10, "once": 11, "doce": 12, "trece": 13, "catorce": 14, "quince": 15,
        "dieciseis": 16, "diecisiete": 17, "dieciocho": 18, "diecinueve": 19, "veinte": 20, "veintiuno": 21,
        "veintiun": 21, "veintidos": 22, "veintitres": 23, "veinticuatro": 24, "veinticinco": 25,
        "veintiseis": 26, "veintisiete": 27, "veintiocho": 28, "veintinueve": 29, "treinta": 30,
        "cuarenta": 40, "sesenta": 60, "noventa": 90,
    ]

    static let meses: [String: Int] = [
        "enero": 1, "febrero": 2, "marzo": 3, "abril": 4, "mayo": 5, "junio": 6, "julio": 7, "agosto": 8,
        "septiembre": 9, "setiembre": 9, "octubre": 10, "noviembre": 11, "diciembre": 12,
    ]

    /// Como `Calendar`: 1 es domingo.
    static let diasDeLaSemana: [String: Int] = [
        "domingo": 1, "lunes": 2, "martes": 3, "miercoles": 4, "jueves": 5, "viernes": 6, "sabado": 7,
    ]

    static let ordinales: [String: Int] = [
        "primer": 1, "primero": 1, "1er": 1, "1o": 1, "segundo": 2, "2o": 2,
        "tercer": 3, "tercero": 3, "3er": 3, "3o": 3, "cuarto": 4, "4o": 4,
    ]

    /// Un número pequeño en cifras o en letra («3», «tres»).
    func numero(_ j: Int) -> Int? {
        guard let palabra = w(j) else { return nil }
        if let valor = Int(palabra), valor > 0, valor < 1000 { return valor }
        return Self.numeros[palabra]
    }

    /// Un año de cuatro cifras. Un número con moneda detrás («2000 euros», «2000 €») o con una
    /// expresión de cantidad delante («más de 2000», «por encima de 2000», «al menos 2000»,
    /// «unos 2000») es un importe. «En 2025», «de 2024» o «2025» a secas, un año. Hay una
    /// excepción: tras «más/menos … que» y «importe(s)/cantidad/valor de», un número entre el
    /// año actual − 15 y el año actual + 1 es un año («¿menos que 2025?», «los importes de
    /// 2025»); fuera de ese tramo sigue siendo una cantidad.
    func año(_ j: Int) -> Int? {
        guard let palabra = w(j), palabra.count == 4, let valor = Int(palabra), (1990...2100).contains(valor),
              !es(j + 1, "euros", "euro", "eur", "e", "€", "eurazos", "pavos", "dolares", "dolar", "usd", "$")
        else { return nil }
        if sigueAUnaCantidad(j), !(esAñoTrasMedida(j) && (añoActual - 15...añoActual + 1).contains(valor)) {
            return nil
        }
        return valor
    }

    /// Lo que se dice delante de un número para decir cuánto: «unos», «más de», «por encima de»,
    /// «superior a», «mayores que», «al menos», «como mínimo». Mira como mucho dos palabras atrás.
    func sigueAUnaCantidad(_ j: Int) -> Bool {
        if es(j - 1, "unos", "unas", "casi", "aproximadamente", "exactamente", "menos", "minimo", "maximo", "mucho", "sumo") {
            return true
        }
        return es(j - 1, "de", "a", "que") && w(j - 2).map { Self.medidas.contains($0) } == true
    }

    static let medidas = [
        "mas", "menos", "mayor", "mayores", "menor", "menores", "superior", "superiores", "inferior", "inferiores",
        "encima", "debajo", "cerca", "alrededor", "importe", "importes", "cantidad", "valor",
    ]

    /// Los dos casos en que un número de cuatro cifras tras una medida puede ser un año si es
    /// reciente: «más/menos/mayor… que 2025» y «importe(s)/cantidad/valor de 2025». «Más de
    /// 2000» o «por encima de 2000» no: ahí es un importe.
    func esAñoTrasMedida(_ j: Int) -> Bool {
        if es(j - 1, "que"), w(j - 2).map({ Self.medidas.contains($0) }) == true { return true }
        return es(j - 1, "de") && es(j - 2, "importe", "importes", "cantidad", "valor")
    }

    func mes(_ j: Int) -> Int? { w(j).flatMap { Self.meses[$0] } }

    /// «de 2025», «del año pasado», «de este año», «de hace dos años», «pasado», «2025».
    func sufijoDeAño(_ j: Int) -> (año: Año, usadas: Int)? {
        if es(j, "de", "del") {
            if let valor = año(j + 1) { return (.explicito(valor), 2) }
            if es(j + 1, "ano"), es(j + 2, "pasado", "anterior") { return (.atras(1), 3) }
            if es(j + 1, "este"), es(j + 2, "ano") { return (.actual, 3) }
            if es(j + 1, "hace"), let n = numero(j + 2), es(j + 3, "ano", "anos") { return (.atras(n), 4) }
        }
        if es(j, "pasado", "pasada", "pasados", "pasadas", "anterior") { return (.anteriorInstancia, 1) }
        if let valor = año(j) { return (.explicito(valor), 1) }
        return nil
    }

    func numeroDeAño(_ año: Año) -> Int? {
        switch año {
        case .explicito(let valor): valor
        case .atras(let n): añoActual - n
        case .actual: añoActual
        case .anteriorInstancia: nil
        }
    }

    /// El mes `numero`: el más reciente que ya empezó, o el del año que se diga.
    func resolverMes(_ numero: Int, _ año: Año?) -> Mes {
        switch año {
        case .anteriorInstancia?:
            return Mes(año: numero >= mesActual.numero ? añoActual - 1 : añoActual, numero: numero)
        case let año?:
            return Mes(año: numeroDeAño(año) ?? añoActual, numero: numero)
        case nil:
            return Mes(año: numero > mesActual.numero ? añoActual - 1 : añoActual, numero: numero)
        }
    }

    /// Un día y un mes: el más reciente que no ha pasado de hoy, o el del año que se diga.
    func resolverFecha(_ dia: Int, _ mes: Int, _ año: Año?) -> Date? {
        if let año, let valor = numeroDeAño(año) { return reloj.fecha(valor, mes, dia) }
        // El 29 de febrero no existe todos los años: se busca el último que ha habido.
        for atras in 0...8 {
            if let fecha = reloj.fecha(añoActual - atras, mes, dia), fecha <= hoy { return fecha }
        }
        return nil
    }

    // MARK: Lecturas

    /// «mi media», «lo normal», «lo habitual», «de costumbre», «que antes», «la media de los
    /// últimos 3 meses»: la media de los meses enteros antes del periodo del que se habla.
    func leerMedia(_ j: Int) -> Resultado? {
        var meses = 6
        var usadas = 0
        if es(j, "media", "promedio") {
            if es(j + 1, "de"), es(j + 2, "los"), es(j + 3, "ultimos"), let n = numero(j + 4), es(j + 5, "meses") {
                meses = n
                usadas = 6
            } else if es(j + 1, "de"), let n = numero(j + 2), es(j + 3, "meses") {
                meses = n
                usadas = 4
            } else if es(j, "promedio") || es(j - 1, "mi", "la", "tu", "su", "de", "una", "nuestra") || p.count == 1 {
                // «Mi media», «la media», «de media». «Media Markt» es un comercio.
                usadas = 1
            } else {
                return nil
            }
        } else if sigue(j, ["que", "antes"]) && !es(j + 2, "de") {
            usadas = 2
        } else {
            let frases = [["lo", "normal"], ["lo", "habitual"], ["de", "costumbre"], ["lo", "de", "siempre"],
                          ["lo", "que", "suelo"], ["un", "mes", "normal"], ["normalmente"], ["habitualmente"]]
            guard let frase = frases.first(where: { sigue(j, $0) }) else { return nil }
            usadas = frase.count
        }
        let mesDeReferencia = referencia.map { Mes(contiene: $0.desde, calendario: reloj.calendario) } ?? mesActual
        return (reloj.media(min(max(meses, 1), 24), hasta: mesDeReferencia.anterior), .otra, usadas)
    }

    /// «del 1 al 15 de noviembre», «entre el 1 y el 15 de noviembre», «del 20 de diciembre al
    /// 6 de enero», «del 20 de diciembre de 2025 al 6 de enero de 2026».
    func leerRangoDeDias(_ j: Int) -> Resultado? {
        guard es(j, "del", "de", "entre", "desde") else { return nil }
        let entre = es(j, "entre")
        let desde = es(j, "desde")
        var k = j + 1
        if es(k, "el", "dia") { k += 1 }
        guard let dia1 = numero(k), dia1 <= 31 else { return nil }
        k += 1
        var mes1: Int?
        var año1: Año?
        if es(k, "de"), let valor = mes(k + 1) {
            mes1 = valor
            k += 2
            if let sufijo = sufijoDeAño(k) {
                año1 = sufijo.año
                k += sufijo.usadas
            }
        }
        let union = entre ? es(k, "y") : desde ? es(k, "hasta", "al", "a") : es(k, "al", "a", "hasta")
        guard union else { return nil }
        k += 1
        if es(k, "el", "dia") { k += 1 }
        guard let dia2 = numero(k), dia2 <= 31, es(k + 1, "de"), let mes2 = mes(k + 2) else { return nil }
        k += 3
        var año2: Año?
        if let sufijo = sufijoDeAño(k) {
            año2 = sufijo.año
            k += sufijo.usadas
        }
        let mesInicio = mes1 ?? mes2
        let cruzaAño = mesInicio > mes2
        var añoFin: Int
        if let año2, let valor = numeroDeAño(año2) {
            añoFin = valor
        } else if let año1, let valor = numeroDeAño(año1) {
            añoFin = valor + (cruzaAño ? 1 : 0)
        } else {
            añoFin = añoActual
            if let inicio = reloj.fecha(cruzaAño ? añoFin - 1 : añoFin, mesInicio, dia1), inicio > hoy { añoFin -= 1 }
        }
        guard let inicio = reloj.fecha(cruzaAño ? añoFin - 1 : añoFin, mesInicio, dia1),
              let fin = reloj.fecha(añoFin, mes2, dia2), inicio <= fin else { return nil }
        return (reloj.fechas(desde: inicio, hasta: reloj.dia(fin, mas: 1)), .otra, k - j)
    }

    /// «de agosto a noviembre», «desde octubre de 2025 hasta marzo», «de agosto hasta hoy»,
    /// «de 2024 a 2025».
    func leerRangoDeMeses(_ j: Int) -> Resultado? {
        guard es(j, "de", "desde") else { return nil }
        var k = j + 1
        if let mes1 = mes(k) {
            k += 1
            var año1: Año?
            if let sufijo = sufijoDeAño(k), numeroDeAño(sufijo.año) != nil {
                año1 = sufijo.año
                k += sufijo.usadas
            }
            guard es(k, "a", "al", "hasta") else { return nil }
            k += 1
            if es(k, "hoy", "ahora") {
                let inicio = resolverMes(mes1, año1)
                return (desdeMes(inicio), .otra, k + 1 - j)
            }
            guard let mes2 = mes(k) else { return nil }
            k += 1
            var año2: Año?
            if let sufijo = sufijoDeAño(k) {
                año2 = sufijo.año
                k += sufijo.usadas
            }
            let fin: Mes
            if let año2 {
                fin = resolverMes(mes2, año2)
            } else if let año1, let valor = numeroDeAño(año1) {
                fin = Mes(año: valor + (mes1 > mes2 ? 1 : 0), numero: mes2)
            } else {
                fin = resolverMes(mes2, nil)
            }
            let inicio = año1 != nil ? resolverMes(mes1, año1) : Mes(año: mes1 <= fin.numero ? fin.año : fin.año - 1, numero: mes1)
            guard inicio <= fin else { return nil }
            return (reloj.meses(inicio, fin), .otra, k - j)
        }
        if let año1 = año(k), es(k + 1, "a", "al", "hasta"), let año2 = año(k + 2), año1 <= año2 {
            let fin = año2 >= añoActual ? mesActual : Mes(año: año2, numero: 12)
            return (reloj.meses(Mes(año: año1, numero: 1), fin), .otra, k + 3 - j)
        }
        return nil
    }

    func desdeMes(_ inicio: Mes) -> Periodo {
        guard inicio < mesActual else { return reloj.mes(mesActual) }
        return reloj.meses(inicio, mesActual, etiqueta: "desde \(reloj.nombreMes(inicio))")
    }

    /// «desde agosto», «desde el 15 de noviembre», «desde 2025», «desde hace 3 meses».
    func leerDesde(_ j: Int) -> Resultado? {
        guard es(j, "desde") else { return nil }
        var k = j + 1
        var resultado: Periodo?
        if es(k, "hace"), let n = numero(k + 1), let unidad = w(k + 2) {
            k += 3
            switch unidad {
            case "dia", "dias": resultado = reloj.ultimosDias(n + 1)
            case "semana", "semanas": resultado = reloj.ultimosDias(7 * n + 1)
            case "mes", "meses":
                let inicio = reloj.calendario.date(byAdding: .month, value: -n, to: reloj.hoyInicio) ?? hoy
                resultado = reloj.fechas(desde: inicio, hasta: reloj.dia(hoy, mas: 1))
            default: return nil
            }
        } else {
            if es(k, "el", "dia") { k += 1 }
            if let dia = numero(k), dia <= 31, es(k + 1, "de"), let valor = mes(k + 2) {
                k += 3
                var año: Año?
                if let sufijo = sufijoDeAño(k) {
                    año = sufijo.año
                    k += sufijo.usadas
                }
                guard let inicio = resolverFecha(dia, valor, año) else { return nil }
                resultado = reloj.fechas(desde: inicio, hasta: reloj.dia(hoy, mas: 1))
            } else if let valor = mes(j + 1) {
                k = j + 2
                var año: Año?
                if let sufijo = sufijoDeAño(k) {
                    año = sufijo.año
                    k += sufijo.usadas
                }
                resultado = desdeMes(resolverMes(valor, año))
            } else if let valor = año(j + 1) {
                k = j + 2
                resultado = valor >= añoActual ? reloj.año(añoActual) : reloj.meses(Mes(año: valor, numero: 1), mesActual, etiqueta: "desde \(valor)")
            }
        }
        guard let resultado else { return nil }
        if es(k, "hasta"), es(k + 1, "hoy", "ahora") { k += 2 }
        return (resultado, .otra, k - j)
    }

    /// «15 de noviembre», «15 de noviembre de 2025», «15/11», «15/11/2025».
    func leerFecha(_ j: Int) -> Resultado? {
        if let palabra = w(j), palabra.contains("/") {
            // Solo cifras entre las barras: «1/x/2» no es el 1 de febrero ni «1/1/-5» un año.
            let trozos = palabra.split(separator: "/", omittingEmptySubsequences: false)
            guard (2...3).contains(trozos.count),
                  trozos.allSatisfy({ (1...4).contains($0.count) && $0.allSatisfy { $0.isASCII && $0.isNumber } })
            else { return nil }
            let partes = trozos.compactMap { Int($0) }
            guard partes.count == trozos.count, (1...31).contains(partes[0]), (1...12).contains(partes[1]) else { return nil }
            var año: Año?
            if partes.count == 3 {
                // «25» es 2025; con cuatro cifras, solo los años que puede tener una transacción.
                let valor = trozos[2].count <= 2 ? 2000 + partes[2] : partes[2]
                guard Cotas.admite(año: valor) else { return nil }
                año = .explicito(valor)
            }
            guard let fecha = resolverFecha(partes[0], partes[1], año) else { return nil }
            return (reloj.dia(fecha), .otra, 1)
        }
        guard let dia = numero(j), dia <= 31, es(j + 1, "de"), let valor = mes(j + 2) else { return nil }
        var k = j + 3
        var año: Año?
        if let sufijo = sufijoDeAño(k) {
            año = sufijo.año
            k += sufijo.usadas
        }
        guard let fecha = resolverFecha(dia, valor, año) else { return nil }
        return (reloj.dia(fecha), .otra, k - j)
    }

    /// «el día 15»: de este mes, o del anterior si aún no ha llegado.
    func leerDiaSuelto(_ j: Int) -> Resultado? {
        guard es(j, "dia"), let dia = numero(j + 1), dia <= 31, !es(j + 2, "de") else { return nil }
        let base = referencia.map { Mes(contiene: $0.desde, calendario: reloj.calendario) } ?? mesActual
        var fecha = reloj.fecha(base.año, base.numero, dia)
        if referencia == nil, fecha.map({ $0 > hoy }) ?? true {
            // El último mes que tuvo ese día y ya empezó: «el día 31» a primeros de diciembre es
            // el 31 de octubre, porque noviembre no tiene 31.
            var mes = base
            fecha = nil
            for _ in 0..<12 {
                if let candidata = reloj.fecha(mes.año, mes.numero, dia), candidata <= hoy {
                    fecha = candidata
                    break
                }
                mes = mes.anterior
            }
        }
        guard let fecha else { return nil }
        return (reloj.dia(fecha), .otra, 2)
    }

    /// «el lunes», «el viernes pasado»: el último que ha habido (hoy, si es ese día).
    func leerDiaDeLaSemana(_ j: Int) -> Resultado? {
        guard let objetivo = w(j).flatMap({ Self.diasDeLaSemana[$0] }) else { return nil }
        let pasado = es(j + 1, "pasado", "anterior")
        let actual = reloj.calendario.component(.weekday, from: hoy)
        var atras = (actual - objetivo + 7) % 7
        if atras == 0 && pasado { atras = 7 }
        return (reloj.dia(reloj.dia(hoy, mas: -atras)), .otra, pasado ? 2 : 1)
    }

    /// «hoy», «ayer», «anteayer», «antes de ayer». «A día de hoy» y «hasta hoy» no nombran un
    /// día: dicen que la cuenta llega hasta ahora, como siempre.
    func leerDias(_ j: Int) -> Resultado? {
        if es(j, "hoy") {
            if es(j - 1, "hasta") || (es(j - 1, "de") && es(j - 2, "dia")) { return nil }
            return (reloj.dia(hoy), .otra, 1)
        }
        if es(j, "ayer") { return (reloj.dia(reloj.dia(hoy, mas: -1)), .otra, 1) }
        if es(j, "anteayer") || sigue(j, ["antes", "de", "ayer"]) {
            return (reloj.dia(reloj.dia(hoy, mas: -2)), .otra, es(j, "anteayer") ? 1 : 3)
        }
        return nil
    }

    /// «la primera semana de noviembre» (del 1 al 7), «la última semana de octubre de 2025»
    /// (sus últimos siete días), «la segunda quincena del mes pasado», «la primera semana del mes».
    func leerParteDelMes(_ j: Int) -> Resultado? {
        let ordenes = ["primera": 1, "1a": 1, "segunda": 2, "2a": 2, "tercera": 3, "3a": 3, "cuarta": 4, "4a": 4, "ultima": 0]
        guard let orden = w(j).flatMap({ ordenes[$0] }), es(j + 1, "semana", "quincena") else { return nil }
        let quincena = es(j + 1, "quincena")
        guard !quincena || orden <= 2 else { return nil }
        var k = j + 2
        let elMes: Mes
        if es(k, "de"), let numero = mes(k + 1) {
            k += 2
            var año: Año?
            if let sufijo = sufijoDeAño(k) {
                año = sufijo.año
                k += sufijo.usadas
            }
            elMes = resolverMes(numero, año)
        } else if sigue(k, ["de", "este", "mes"]) {
            elMes = mesActual
            k += 3
        } else if sigue(k, ["del", "mes"]) {
            k += 2
            if es(k, "pasado", "anterior") {
                elMes = mesActual.anterior
                k += 1
            } else {
                elMes = mesActual
            }
        } else {
            return nil
        }
        let inicio = elMes.inicio(calendario: reloj.calendario)
        let fin = elMes.siguiente.inicio(calendario: reloj.calendario)
        let desde: Date
        let hasta: Date
        if quincena {
            desde = orden == 1 ? inicio : reloj.dia(inicio, mas: 15)
            hasta = orden == 1 ? reloj.dia(inicio, mas: 15) : fin
        } else if orden == 0 {
            desde = reloj.dia(fin, mas: -7)
            hasta = fin
        } else {
            desde = reloj.dia(inicio, mas: 7 * (orden - 1))
            hasta = reloj.dia(inicio, mas: 7 * orden)
        }
        return (reloj.fechas(desde: desde, hasta: hasta), .otra, k - j)
    }

    /// «el mes que viene», «el próximo mes», «la semana que viene», «el año que viene»: aún no
    /// han llegado, y se dice así en vez de responder con este mes.
    func leerLoQueViene(_ j: Int) -> Resultado? {
        let unidad: String
        let usadas: Int
        if es(j, "mes", "semana", "ano"), sigue(j + 1, ["que", "viene"]) {
            unidad = p[j]
            usadas = 3
        } else if es(j, "mes", "semana", "ano"), es(j + 1, "proximo", "proxima") {
            unidad = p[j]
            usadas = 2
        } else if es(j, "proximo", "proxima"), es(j + 1, "mes", "semana", "ano") {
            unidad = p[j + 1]
            usadas = 2
        } else {
            return nil
        }
        switch unidad {
        case "mes": return (reloj.mes(mesActual.siguiente), .otra, usadas)
        case "semana": return (reloj.semana(reloj.dia(hoy, mas: 7)), .otra, usadas)
        default: return (reloj.año(añoActual + 1), .otra, usadas)
        }
    }

    /// «la semana pasada», «la semana anterior», «la semana del 9 de noviembre», «el fin de
    /// semana», «el fin de semana pasado».
    func leerSemanas(_ j: Int) -> Resultado? {
        if es(j, "semana") {
            if es(j + 1, "pasada") { return (reloj.semana(reloj.dia(hoy, mas: -7)), .otra, 2) }
            if es(j + 1, "anterior") {
                if let referencia, referencia.clase == .semana { return (reloj.anterior(referencia), .otra, 2) }
                return (reloj.semana(reloj.dia(hoy, mas: -7)), .otra, 2)
            }
            if es(j + 1, "del"), let dia = numero(j + 2), es(j + 3, "de"), let valor = mes(j + 4),
               let fecha = resolverFecha(dia, valor, nil) {
                return (reloj.semana(fecha), .otra, 5)
            }
            return nil
        }
        if sigue(j, ["fin", "de", "semana"]) {
            let sabado = reloj.ultimoSabado()
            if es(j + 3, "pasado", "anterior") {
                let enCurso = hoy < reloj.dia(sabado, mas: 2)
                return (reloj.finDeSemana(enCurso ? reloj.dia(sabado, mas: -7) : sabado), .otra, 4)
            }
            return (reloj.finDeSemana(sabado), .otra, 3)
        }
        return nil
    }

    /// «el mismo mes del año pasado», «las mismas fechas de 2025», «el mismo periodo hace un año».
    func leerMismo(_ j: Int) -> Resultado? {
        guard es(j, "mismo", "misma", "mismas", "mismos") else { return nil }
        var k = j + 1
        guard es(k, "mes", "periodo", "fechas", "semana", "trimestre", "semestre", "dia", "dias", "fin") else { return nil }
        let esSemana = es(k, "semana")
        if es(k, "fin") {
            guard sigue(k + 1, ["de", "semana"]) else { return nil }
            k += 3
        } else {
            k += 1
        }
        let añoDeReferencia = referencia.map { reloj.calendario.component(.year, from: $0.desde) } ?? añoActual
        var atras = 1
        if es(k, "del", "de"), es(k + 1, "ano"), es(k + 2, "pasado", "anterior") {
            k += 3
        } else if es(k, "de", "del"), let valor = año(k + 1) {
            // Con el año a la vista, se mueve lo que haga falta: hacia atrás, hacia delante o nada.
            atras = añoDeReferencia - valor
            k += 2
        } else if es(k, "hace"), let n = numero(k + 1), es(k + 2, "ano", "anos") {
            atras = n
            k += 3
        } else {
            return nil
        }
        var periodo = referencia ?? (esSemana ? reloj.semana(hoy) : reloj.mes(mesActual))
        if atras < 0 {
            for _ in 0..<(-atras) { periodo = reloj.dentroDeUnAño(periodo) }
        } else {
            for _ in 0..<atras { periodo = reloj.haceUnAño(periodo) }
        }
        return (periodo, .otra, k - j)
    }

    /// «hace 3 meses» (ese mes), «hace 2 semanas», «hace 5 días», «hace un año» (el mismo
    /// periodo un año antes).
    func leerHace(_ j: Int) -> Resultado? {
        guard es(j, "hace"), let n = numero(j + 1), let unidad = w(j + 2) else { return nil }
        switch unidad {
        case "dia", "dias": return (reloj.dia(reloj.dia(hoy, mas: -n)), .otra, 3)
        case "semana", "semanas": return (reloj.semana(reloj.dia(hoy, mas: -7 * n)), .otra, 3)
        case "mes", "meses": return (reloj.mes(mesActual.desplazado(-n)), n == 1 ? .mesPasado : .otra, 3)
        case "ano", "anos":
            var periodo = referencia ?? reloj.mes(mesActual)
            for _ in 0..<n { periodo = reloj.haceUnAño(periodo) }
            return (periodo, .otra, 3)
        default: return nil
        }
    }

    /// «los últimos 30 días», «las últimas 2 semanas», «los últimos 3 meses», «el último año»,
    /// «el último mes» (el mes pasado), «los últimos meses» (3).
    func leerUltimos(_ j: Int) -> Resultado? {
        guard es(j, "ultimos", "ultimas", "ultimo", "ultima") else { return nil }
        if let n = numero(j + 1), let unidad = w(j + 2) {
            switch unidad {
            case "dia", "dias": return (reloj.ultimosDias(n), .otra, 3)
            case "semana", "semanas":
                return (reloj.ultimosDias(7 * n, etiqueta: n == 1 ? "la última semana" : "las últimas \(n) semanas"), .otra, 3)
            case "mes", "meses": return (reloj.ultimosMeses(n), .otra, 3)
            case "ano", "anos":
                return (reloj.meses(mesActual.desplazado(-12 * n), mesActual.anterior,
                                    etiqueta: n == 1 ? "el último año" : "los últimos \(n) años"), .otra, 3)
            default: return nil
            }
        }
        if es(j + 1, "mes") { return (reloj.mes(mesActual.anterior), .mesPasado, 2) }
        if es(j + 1, "semana") { return (reloj.ultimosDias(7, etiqueta: "la última semana"), .otra, 2) }
        if es(j + 1, "ano") { return (reloj.ultimosMeses(12), .otra, 2) }
        if es(j + 1, "meses") { return (reloj.ultimosMeses(3), .otra, 2) }
        if es(j + 1, "dias") { return (reloj.ultimosDias(7, etiqueta: "los últimos días"), .otra, 2) }
        if es(j + 1, "trimestre") { return (reloj.anterior(trimestreActual()), .otra, 2) }
        if sigue(j + 1, ["fin", "de", "semana"]) {
            let sabado = reloj.ultimoSabado()
            let enCurso = hoy < reloj.dia(sabado, mas: 2)
            return (reloj.finDeSemana(enCurso ? reloj.dia(sabado, mas: -7) : sabado), .otra, 4)
        }
        return nil
    }

    func trimestreActual() -> Periodo { reloj.trimestre(año: añoActual, numero: (mesActual.numero - 1) / 3 + 1) }
    func semestreActual() -> Periodo { reloj.semestre(año: añoActual, numero: mesActual.numero <= 6 ? 1 : 2) }

    /// «este mes», «esta semana», «este fin de semana», «este año», «este trimestre», «este
    /// verano», «esta Navidad», «en lo que va de mes / año / semana».
    func leerEste(_ j: Int) -> Resultado? {
        if sigue(j, ["lo", "que", "va"]) || sigue(j, ["lo", "que", "llevamos"]) {
            guard es(j + 3, "de") else { return (reloj.mes(mesActual), .mesActual, 3) }
            switch w(j + 4) {
            case "mes": return (reloj.mes(mesActual), .mesActual, 5)
            case "ano": return (reloj.año(añoActual), .añoEnCurso, 5)
            case "semana": return (reloj.semana(hoy), .otra, 5)
            case "trimestre": return (trimestreActual(), .otra, 5)
            default: return (reloj.mes(mesActual), .mesActual, 3)
            }
        }
        guard es(j, "este", "esta", "estas", "estos") else { return nil }
        switch w(j + 1) {
        case "mes": return (reloj.mes(mesActual), .mesActual, 2)
        case "semana":
            if es(j + 2, "santa") { return (reloj.masCercana(.semanaSanta), .otra, 3) }
            return (reloj.semana(hoy), .otra, 2)
        case "fin":
            guard sigue(j + 2, ["de", "semana"]) else { return nil }
            return (reloj.finDeSemana(reloj.ultimoSabado()), .otra, 4)
        case "ano": return (reloj.año(añoActual), .añoEnCurso, 2)
        case "trimestre": return (trimestreActual(), .otra, 2)
        case "semestre": return (semestreActual(), .otra, 2)
        case "navidad", "navidades": return (reloj.masCercana(.navidad), .otra, 2)
        case "black":
            guard es(j + 2, "friday") else { return nil }
            return (reloj.masCercana(.blackFriday), .otra, 3)
        default:
            if let temporada = temporada(j + 1) { return (reloj.ultima(temporada), .otra, 2) }
            return nil
        }
    }

    /// «el mes pasado», «el mes anterior» (al nombrado antes, si lo hay).
    func leerMesPasado(_ j: Int) -> Resultado? {
        guard es(j, "mes") else { return nil }
        if es(j + 1, "pasado") { return (reloj.mes(mesActual.anterior), .mesPasado, 2) }
        if es(j + 1, "anterior") {
            if let referencia, referencia.clase == .mes { return (reloj.anterior(referencia), .otra, 2) }
            return (reloj.mes(mesActual.anterior), .mesPasado, 2)
        }
        return nil
    }

    /// «el primer trimestre», «el tercer trimestre de 2025», «Q3», «el trimestre pasado», «el
    /// segundo semestre».
    func leerTrimestre(_ j: Int) -> Resultado? {
        var numero: Int?
        var semestre = false
        var k = j
        if let palabra = w(j), palabra.count == 2, palabra.hasPrefix("q"), let valor = Int(palabra.dropFirst()), (1...4).contains(valor) {
            numero = valor
            k = j + 1
        } else if let valor = w(j).flatMap({ Self.ordinales[$0] }) ?? (es(j + 1, "trimestre", "semestre") ? self.numero(j) : nil),
                  es(j + 1, "trimestre", "semestre") {
            numero = valor
            semestre = es(j + 1, "semestre")
            k = j + 2
        } else if es(j, "trimestre", "semestre"), es(j + 1, "pasado", "anterior") {
            let esSemestre = es(j, "semestre")
            if es(j + 1, "anterior"), let referencia,
               referencia.clase == (esSemestre ? .semestre : .trimestre) {
                return (reloj.anterior(referencia), .otra, 2)
            }
            return (reloj.anterior(esSemestre ? semestreActual() : trimestreActual()), .otra, 2)
        }
        guard let numero, numero >= 1, numero <= (semestre ? 2 : 4) else { return nil }
        var año: Año?
        if let sufijo = sufijoDeAño(k) {
            año = sufijo.año
            k += sufijo.usadas
        }
        let primerMes = Mes(año: añoActual, numero: semestre ? (numero == 1 ? 1 : 7) : (numero - 1) * 3 + 1)
        var valor = año.flatMap(numeroDeAño) ?? añoActual
        switch año {
        case nil:
            // El más reciente que ya empezó.
            if primerMes > mesActual { valor -= 1 }
        case .anteriorInstancia?:
            // El más reciente que ya terminó.
            if primerMes.desplazado(semestre ? 5 : 2) >= mesActual { valor -= 1 }
        default:
            break
        }
        return (semestre ? reloj.semestre(año: valor, numero: numero) : reloj.trimestre(año: valor, numero: numero), .otra, k - j)
    }

    func temporada(_ j: Int) -> Temporada? {
        switch w(j) {
        case "primavera": .primavera
        case "verano": .verano
        case "otono": .otoño
        case "invierno": .invierno
        default: nil
        }
    }

    /// «en verano», «el verano pasado», «el verano de 2025», «el invierno de 2025» (el de su enero).
    func leerTemporada(_ j: Int) -> Resultado? {
        guard let temporada = temporada(j) else { return nil }
        var k = j + 1
        let periodo: Periodo
        if let sufijo = sufijoDeAño(k) {
            k += sufijo.usadas
            if case .anteriorInstancia = sufijo.año {
                let ultima = reloj.ultima(temporada)
                periodo = ultima.hasta <= hoy ? ultima : reloj.anterior(ultima)
            } else {
                periodo = reloj.temporada(temporada, año: numeroDeAño(sufijo.año) ?? añoActual)
            }
        } else {
            periodo = reloj.ultima(temporada)
        }
        return (periodo, .otra, k - j)
    }

    /// «en Navidad», «las Navidades pasadas», «la Semana Santa de 2025», «el Black Friday».
    func leerFiesta(_ j: Int) -> Resultado? {
        let fiesta: Fiesta
        var k: Int
        if es(j, "navidad", "navidades") {
            fiesta = .navidad
            k = j + 1
        } else if sigue(j, ["semana", "santa"]) {
            fiesta = .semanaSanta
            k = j + 2
        } else if sigue(j, ["black", "friday"]) {
            fiesta = .blackFriday
            k = j + 2
        } else {
            return nil
        }
        let periodo: Periodo
        if let sufijo = sufijoDeAño(k) {
            k += sufijo.usadas
            if case .anteriorInstancia = sufijo.año {
                let ultima = reloj.ultima(fiesta)
                periodo = ultima.hasta <= hoy ? ultima : reloj.anterior(ultima)
            } else {
                periodo = reloj.fiesta(fiesta, año: numeroDeAño(sufijo.año) ?? añoActual)
            }
        } else {
            periodo = reloj.ultima(fiesta)
        }
        return (periodo, .otra, k - j)
    }

    /// «el año pasado», «el año anterior», «el año pasado por estas fechas», «en 2025».
    func leerAño(_ j: Int) -> Resultado? {
        if sigue(j, ["ano", "pasado", "por", "estas", "fechas"]) {
            return (reloj.haceUnAño(referencia ?? reloj.mes(mesActual)), .otra, 5)
        }
        if es(j, "ano"), es(j + 1, "pasado") { return (reloj.año(añoActual - 1), .otra, 2) }
        if es(j, "ano"), es(j + 1, "anterior") {
            if let referencia, referencia.clase == .año { return (reloj.anterior(referencia), .otra, 2) }
            return (reloj.año(añoActual - 1), .otra, 2)
        }
        if let valor = año(j) {
            // Un año escrito con su número es ese año aunque sea el en curso: «este año», no.
            return (reloj.año(valor), .otra, 1)
        }
        return nil
    }

    /// «octubre», «octubre de 2025», «marzo del año pasado», «el noviembre pasado».
    func leerMes(_ j: Int) -> Resultado? {
        guard let numero = mes(j) else { return nil }
        guard let sufijo = sufijoDeAño(j + 1) else {
            return (reloj.mes(resolverMes(numero, nil)), .mesPorNombre(numero), 1)
        }
        return (reloj.mes(resolverMes(numero, sufijo.año)), .otra, 1 + sufijo.usadas)
    }
}
