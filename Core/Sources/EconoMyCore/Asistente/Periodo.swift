import Foundation

/// Las estaciones, por meses enteros: el invierno va de diciembre a febrero.
public enum Temporada: String, Codable, Sendable, CaseIterable {
    case primavera, verano, otoño, invierno
}

/// Fechas señaladas que se nombran por su nombre.
public enum Fiesta: String, Codable, Sendable, CaseIterable {
    /// Del 20 de diciembre al 6 de enero.
    case navidad
    /// Del Domingo de Ramos al Lunes de Pascua.
    case semanaSanta
    /// Del viernes siguiente al cuarto jueves de noviembre al lunes después.
    case blackFriday
}

/// De qué tipo es un periodo: sirve para encontrar el anterior equivalente.
public enum ClasePeriodo: Hashable, Codable, Sendable {
    case dia, semana, finDeSemana, mes, trimestre, semestre, año
    case temporada(Temporada)
    case fiesta(Fiesta)
    /// Unas fechas cualquiera: «del 1 al 15 de noviembre», «los últimos 30 días».
    case fechas
    /// Varios meses enteros seguidos: «de agosto a noviembre», «los últimos 3 meses».
    case meses
    /// La media mensual de unos meses enteros.
    case media(meses: Int)
}

/// Un periodo cualquiera de una pregunta, con sus fechas exactas y cómo se nombra.
public struct Periodo: Hashable, Codable, Sendable {
    /// Primer instante que entra.
    public var desde: Date
    /// Primer instante que ya no entra.
    public var hasta: Date
    public var clase: ClasePeriodo
    /// En una frase: «en octubre», «la semana pasada», «en la Navidad de 2025».
    public var nombre: String
    /// Sin preposición, para «a estas alturas de…»: «octubre», «la semana pasada».
    public var base: String
    /// En una barra o un apartado: «Octubre», «Navidad de 2025».
    public var titulo: String

    public init(desde: Date, hasta: Date, clase: ClasePeriodo, nombre: String, base: String, titulo: String) {
        self.desde = desde
        self.hasta = hasta
        self.clase = clase
        self.nombre = nombre
        self.base = base
        self.titulo = titulo
    }

    /// Un periodo guardado con el fin antes del inicio, o con fechas de otro milenio, es un error
    /// de decodificación: de `PeriodoConsulta.rango` salen meses de ahí, y miles de años de meses
    /// no caben en memoria.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let desde = try c.decode(Date.self, forKey: .desde)
        let hasta = try c.decode(Date.self, forKey: .hasta)
        let admitidas = Self.primerInstanteAdmitido...Self.ultimoInstanteAdmitido
        guard desde <= hasta, admitidas.contains(desde), admitidas.contains(hasta) else {
            throw DecodingError.dataCorruptedError(
                forKey: .hasta, in: c, debugDescription: "El periodo termina antes de empezar o queda fuera del calendario")
        }
        self.desde = desde
        self.hasta = hasta
        let clase = try c.decode(ClasePeriodo.self, forKey: .clase)
        // Una media de 0 o de −1 meses haría fallar `0..<mesesDeMedia`: se admiten de 1 a 24.
        if case let .media(meses) = clase, !(1...24).contains(meses) {
            throw DecodingError.dataCorruptedError(
                forKey: .clase, in: c, debugDescription: "La media tiene que ser de entre 1 y 24 meses")
        }
        self.clase = clase
        nombre = try c.decode(String.self, forKey: .nombre)
        base = try c.decode(String.self, forKey: .base)
        titulo = try c.decode(String.self, forKey: .titulo)
    }

    /// Los años que el calendario sabe situar (los mismos que `Mes`).
    private static let primerInstanteAdmitido = Mes(año: Mes.añosDelCalendario.lowerBound, numero: 1).inicio()
    private static let ultimoInstanteAdmitido = Mes(año: Mes.añosDelCalendario.upperBound, numero: 12).siguiente.inicio()

    public var esMedia: Bool {
        if case .media = clase { return true }
        return false
    }

    /// Entre cuántos meses se divide (1 si no es una media).
    public var mesesDeMedia: Int {
        if case let .media(meses) = clase { return meses }
        return 1
    }

    public func contiene(_ fecha: Date) -> Bool { fecha >= desde && fecha < hasta }
}

/// Crea los periodos con su nombre, que depende del día de hoy («este mes», «en octubre de
/// 2025»), y encuentra el anterior de cada uno.
public struct RelojDePeriodos: Sendable {
    public let hoy: Date
    public let calendario: Calendar

    public init(hoy: Date, calendario: Calendar = .madrid) {
        self.hoy = hoy
        self.calendario = calendario
    }

    public var mesActual: Mes { Mes(contiene: hoy, calendario: calendario) }
    var añoActual: Int { mesActual.año }
    var hoyInicio: Date { calendario.startOfDay(for: hoy) }

    // MARK: Fechas

    func dia(_ fecha: Date, mas dias: Int) -> Date {
        calendario.date(byAdding: .day, value: dias, to: calendario.startOfDay(for: fecha)) ?? fecha
    }

    func fecha(_ año: Int, _ mes: Int, _ dia: Int) -> Date? {
        guard Mes.añosDelCalendario.contains(año), (1...12).contains(mes), dia >= 1 else { return nil }
        let inicio = Mes(año: año, numero: mes).inicio(calendario: calendario)
        guard let dias = calendario.range(of: .day, in: .month, for: inicio)?.count, dia <= dias else { return nil }
        return calendario.date(byAdding: .day, value: dia - 1, to: inicio)
    }

    func dias(desde: Date, hasta: Date) -> Int {
        calendario.dateComponents([.day], from: calendario.startOfDay(for: desde), to: calendario.startOfDay(for: hasta)).day ?? 0
    }

    /// El lunes de la semana de esa fecha.
    func lunes(de fecha: Date) -> Date {
        let diaSemana = calendario.component(.weekday, from: fecha)  // 1 = domingo
        return dia(fecha, mas: -((diaSemana + 5) % 7))
    }

    /// El sábado del último fin de semana que ya empezó.
    func ultimoSabado() -> Date {
        let diaSemana = calendario.component(.weekday, from: hoy)  // 7 = sábado
        return dia(hoy, mas: -(diaSemana % 7))
    }

    // MARK: Nombres

    static let ordinales = ["primer", "segundo", "tercer", "cuarto"]

    func mayuscula(_ texto: String) -> String { texto.prefix(1).uppercased() + texto.dropFirst() }

    /// «15 de noviembre» (con el año si no es el actual).
    func diaYMes(_ fecha: Date, conAño: Bool? = nil) -> String {
        let partes = calendario.dateComponents([.year, .month, .day], from: fecha)
        let año = partes.year ?? añoActual
        let texto = "\(partes.day ?? 1) de \(Meses.nombres[(partes.month ?? 1) - 1])"
        return (conAño ?? (año != añoActual)) ? "\(texto) de \(año)" : texto
    }

    /// «20 dic» o «20 dic 2025», para las fuentes.
    func fechaCorta(_ fecha: Date) -> String {
        let partes = calendario.dateComponents([.year, .month, .day], from: fecha)
        let texto = "\(partes.day ?? 1) \(Meses.abreviados[(partes.month ?? 1) - 1])"
        return partes.year == añoActual ? texto : "\(texto) \(partes.year ?? añoActual)"
    }

    func nombreMes(_ mes: Mes, conAño: Bool? = nil) -> String {
        (conAño ?? (mes.año != añoActual)) ? "\(Meses.nombre(mes)) de \(mes.año)" : Meses.nombre(mes)
    }

    // MARK: Periodos

    public func dia(_ fecha: Date) -> Periodo {
        let inicio = calendario.startOfDay(for: fecha)
        let base = switch dias(desde: inicio, hasta: hoy) {
        case 0: "hoy"
        case 1: "ayer"
        case 2: "anteayer"
        default: "el \(diaYMes(inicio))"
        }
        let titulo = base.hasPrefix("el ") ? mayuscula(diaYMes(inicio)) : mayuscula(base)
        return Periodo(desde: inicio, hasta: dia(inicio, mas: 1), clase: .dia, nombre: base, base: base, titulo: titulo)
    }

    public func semana(_ fecha: Date) -> Periodo {
        let inicio = lunes(de: fecha)
        let actual = lunes(de: hoy)
        let base = inicio == actual ? "esta semana"
            : inicio == dia(actual, mas: -7) ? "la semana pasada"
            : "la semana del \(diaYMes(inicio))"
        return Periodo(desde: inicio, hasta: dia(inicio, mas: 7), clase: .semana, nombre: base, base: base, titulo: mayuscula(base))
    }

    public func finDeSemana(_ sabado: Date) -> Periodo {
        let inicio = calendario.startOfDay(for: sabado)
        let hasta = dia(inicio, mas: 2)
        let ultimo = ultimoSabado()
        let base = hoy >= inicio && hoy < hasta ? "este fin de semana"
            : inicio == ultimo || inicio == dia(ultimo, mas: -7) && hoy < dia(ultimo, mas: 2) ? "el fin de semana pasado"
            : "el fin de semana del \(diaYMes(inicio))"
        return Periodo(desde: inicio, hasta: hasta, clase: .finDeSemana, nombre: base, base: base, titulo: mayuscula(base))
    }

    public func mes(_ mes: Mes) -> Periodo {
        let actual = mes == mesActual
        let base = actual ? "este mes" : nombreMes(mes)
        return Periodo(
            desde: mes.inicio(calendario: calendario), hasta: mes.siguiente.inicio(calendario: calendario), clase: .mes,
            nombre: actual ? base : "en \(base)", base: base, titulo: mayuscula(base))
    }

    /// Meses enteros seguidos. `etiqueta` cambia cómo se nombra («los últimos 3 meses»).
    public func meses(_ inicio: Mes, _ fin: Mes, etiqueta: String? = nil) -> Periodo {
        if inicio == fin && etiqueta == nil { return mes(inicio) }
        let (primero, ultimo) = inicio <= fin ? (inicio, fin) : (fin, inicio)
        let base: String
        if let etiqueta {
            base = etiqueta
        } else if primero.año == ultimo.año {
            base = "de \(Meses.nombre(primero)) a \(nombreMes(ultimo))"
        } else {
            base = "de \(nombreMes(primero, conAño: true)) a \(nombreMes(ultimo, conAño: true))"
        }
        let nombre = etiqueta.map { $0.hasPrefix("desde") ? $0 : "en \($0)" } ?? base
        return Periodo(
            desde: primero.inicio(calendario: calendario), hasta: ultimo.siguiente.inicio(calendario: calendario),
            clase: .meses, nombre: nombre, base: base, titulo: mayuscula(base))
    }

    /// Los `n` meses enteros antes del actual.
    public func ultimosMeses(_ n: Int) -> Periodo {
        let n = max(n, 1)
        let etiqueta = n == 1 ? "el último mes" : n == 12 ? "el último año" : "los últimos \(n) meses"
        return meses(mesActual.desplazado(-n), mesActual.anterior, etiqueta: etiqueta)
    }

    public func trimestre(año: Int, numero: Int) -> Periodo {
        let numero = min(max(numero, 1), 4)
        let primero = Mes(año: año, numero: (numero - 1) * 3 + 1)
        let actual = primero <= mesActual && mesActual <= primero.desplazado(2)
        let ordinal = Self.ordinales[numero - 1]
        let base = actual ? "este trimestre" : "el \(ordinal) trimestre" + (año != añoActual ? " de \(año)" : "")
        return Periodo(
            desde: primero.inicio(calendario: calendario), hasta: primero.desplazado(3).inicio(calendario: calendario),
            clase: .trimestre, nombre: actual ? base : "en \(base)", base: base,
            titulo: actual ? "Este trimestre" : mayuscula("\(ordinal) trimestre" + (año != añoActual ? " de \(año)" : "")))
    }

    public func semestre(año: Int, numero: Int) -> Periodo {
        let numero = min(max(numero, 1), 2)
        let primero = Mes(año: año, numero: numero == 1 ? 1 : 7)
        let actual = primero <= mesActual && mesActual <= primero.desplazado(5)
        let ordinal = Self.ordinales[numero - 1]
        let base = actual ? "este semestre" : "el \(ordinal) semestre" + (año != añoActual ? " de \(año)" : "")
        return Periodo(
            desde: primero.inicio(calendario: calendario), hasta: primero.desplazado(6).inicio(calendario: calendario),
            clase: .semestre, nombre: actual ? base : "en \(base)", base: base,
            titulo: actual ? "Este semestre" : mayuscula("\(ordinal) semestre" + (año != añoActual ? " de \(año)" : "")))
    }

    public func año(_ año: Int) -> Periodo {
        let actual = año == añoActual
        let base = actual ? "este año" : "\(año)"
        return Periodo(
            desde: Mes(año: año, numero: 1).inicio(calendario: calendario),
            hasta: Mes(año: año + 1, numero: 1).inicio(calendario: calendario),
            clase: .año, nombre: actual ? base : "en \(año)", base: base, titulo: mayuscula(base))
    }

    /// `año` es el de su enero en el invierno (el de 2025 va de diciembre de 2024 a febrero de 2025).
    public func temporada(_ temporada: Temporada, año: Int) -> Periodo {
        let primero = switch temporada {
        case .primavera: Mes(año: año, numero: 3)
        case .verano: Mes(año: año, numero: 6)
        case .otoño: Mes(año: año, numero: 9)
        case .invierno: Mes(año: año - 1, numero: 12)
        }
        let desde = primero.inicio(calendario: calendario)
        let hasta = primero.desplazado(3).inicio(calendario: calendario)
        let articulo = temporada == .primavera ? "la" : "el"
        let demostrativo = temporada == .primavera ? "esta" : "este"
        let nombreTemporada = temporada == .otoño ? "otoño" : temporada.rawValue
        let años = temporada == .invierno ? "\(año - 1)-\(String(año).suffix(2))" : "\(año)"
        if hoy >= desde && hoy < hasta {
            let base = "\(demostrativo) \(nombreTemporada)"
            return Periodo(desde: desde, hasta: hasta, clase: .temporada(temporada), nombre: base, base: base, titulo: mayuscula(base))
        }
        let base = "\(articulo) \(nombreTemporada) de \(años)"
        return Periodo(
            desde: desde, hasta: hasta, clase: .temporada(temporada), nombre: "en \(base)", base: base,
            titulo: mayuscula("\(nombreTemporada) de \(años)"))
    }

    public func fiesta(_ fiesta: Fiesta, año: Int) -> Periodo {
        let desde: Date
        let hasta: Date
        let nombreFiesta: String
        let articulo: String
        switch fiesta {
        case .navidad:
            desde = fecha(año, 12, 20) ?? hoy
            // Del 20 de diciembre al 6 de enero: 18 días.
            hasta = dia(desde, mas: 18)
            nombreFiesta = "Navidad"
            articulo = "la"
        case .semanaSanta:
            let pascua = Self.domingoDePascua(año, reloj: self)
            desde = dia(pascua, mas: -7)
            hasta = dia(pascua, mas: 2)
            nombreFiesta = "Semana Santa"
            articulo = "la"
        case .blackFriday:
            // El cuarto jueves de noviembre es Acción de Gracias; el viernes siguiente, Black Friday.
            let primero = fecha(año, 11, 1) ?? hoy
            let diaSemana = calendario.component(.weekday, from: primero)  // 5 = jueves
            let primerJueves = dia(primero, mas: (5 - diaSemana + 7) % 7)
            desde = dia(primerJueves, mas: 22)
            hasta = dia(desde, mas: 4)
            nombreFiesta = "Black Friday"
            articulo = "el"
        }
        if hoy >= desde && hoy < hasta {
            let base = "\(articulo == "la" ? "esta" : "este") \(nombreFiesta)"
            return Periodo(desde: desde, hasta: hasta, clase: .fiesta(fiesta), nombre: base, base: base, titulo: mayuscula(base))
        }
        let base = "\(articulo) \(nombreFiesta) de \(año)"
        return Periodo(
            desde: desde, hasta: hasta, clase: .fiesta(fiesta), nombre: "en \(base)", base: base,
            titulo: "\(nombreFiesta) de \(año)")
    }

    /// Unas fechas, `hasta` sin incluir. Si acaba hoy y empieza antes, se nombra «desde el…».
    public func fechas(desde: Date, hasta: Date) -> Periodo {
        let inicio = calendario.startOfDay(for: min(desde, hasta))
        let fin = calendario.startOfDay(for: max(desde, hasta))
        guard dias(desde: inicio, hasta: fin) > 1 else { return dia(inicio) }
        let ultimo = dia(fin, mas: -1)
        let base: String
        if fin == dia(hoy, mas: 1) {
            base = "desde el \(diaYMes(inicio))"
        } else {
            let (añoA, mesA) = (calendario.component(.year, from: inicio), calendario.component(.month, from: inicio))
            let (añoB, mesB) = (calendario.component(.year, from: ultimo), calendario.component(.month, from: ultimo))
            if añoA == añoB && mesA == mesB {
                base = "del \(calendario.component(.day, from: inicio)) al \(diaYMes(ultimo))"
            } else if añoA == añoB {
                base = "del \(diaYMes(inicio, conAño: false)) al \(diaYMes(ultimo))"
            } else {
                base = "del \(diaYMes(inicio, conAño: true)) al \(diaYMes(ultimo, conAño: true))"
            }
        }
        return Periodo(desde: inicio, hasta: fin, clase: .fechas, nombre: base, base: base, titulo: mayuscula(base))
    }

    /// Los últimos `n` días, hoy incluido.
    public func ultimosDias(_ n: Int, etiqueta: String? = nil) -> Periodo {
        let n = max(n, 1)
        let base = etiqueta ?? (n == 1 ? "hoy" : "los últimos \(n) días")
        let hasta = dia(hoy, mas: 1)
        return Periodo(
            desde: dia(hoy, mas: -(n - 1)), hasta: hasta, clase: .fechas, nombre: n == 1 ? base : "en \(base)",
            base: base, titulo: mayuscula(base))
    }

    /// La media mensual de los `n` meses enteros que acaban en `hasta`.
    public func media(_ n: Int, hasta: Mes) -> Periodo {
        let n = max(n, 1)
        let inicio = hasta.desplazado(-(n - 1))
        let base = n == 1 ? "tu media del último mes" : "tu media de los últimos \(n) meses"
        return Periodo(
            desde: inicio.inicio(calendario: calendario), hasta: hasta.siguiente.inicio(calendario: calendario),
            clase: .media(meses: n), nombre: "de media", base: base,
            titulo: n == 1 ? "Tu media (1 mes)" : "Tu media (\(n) meses)")
    }

    // MARK: Anterior

    /// El periodo equivalente justo antes: el mes anterior, la semana anterior, la Navidad del
    /// año anterior... Una media se queda igual.
    public func anterior(_ periodo: Periodo) -> Periodo {
        let mesDesde = Mes(contiene: periodo.desde, calendario: calendario)
        let año = calendario.component(.year, from: periodo.desde)
        switch periodo.clase {
        case .dia: return dia(dia(periodo.desde, mas: -1))
        case .semana: return semana(dia(periodo.desde, mas: -7))
        case .finDeSemana: return finDeSemana(dia(periodo.desde, mas: -7))
        case .mes: return mes(mesDesde.anterior)
        case .trimestre:
            let previo = mesDesde.desplazado(-3)
            return trimestre(año: previo.año, numero: (previo.numero - 1) / 3 + 1)
        case .semestre:
            let previo = mesDesde.desplazado(-6)
            return semestre(año: previo.año, numero: previo.numero <= 6 ? 1 : 2)
        case .año: return self.año(año - 1)
        case .temporada(let temporada):
            return self.temporada(temporada, año: (temporada == .invierno ? año + 1 : año) - 1)
        case .fiesta(let fiesta): return self.fiesta(fiesta, año: año - 1)
        case .fechas:
            let largo = dias(desde: periodo.desde, hasta: periodo.hasta)
            return fechas(desde: dia(periodo.desde, mas: -largo), hasta: periodo.desde)
        case .meses:
            let ultimo = Mes(contiene: periodo.hasta.addingTimeInterval(-1), calendario: calendario)
            let numero = (ultimo.año - mesDesde.año) * 12 + ultimo.numero - mesDesde.numero + 1
            return meses(mesDesde.desplazado(-numero), mesDesde.anterior)
        case .media: return periodo
        }
    }

    /// El mismo periodo un año antes.
    public func haceUnAño(_ periodo: Periodo) -> Periodo {
        let mesDesde = Mes(contiene: periodo.desde, calendario: calendario)
        let año = calendario.component(.year, from: periodo.desde)
        switch periodo.clase {
        case .dia: return dia(calendario.date(byAdding: .year, value: -1, to: periodo.desde) ?? periodo.desde)
        case .semana: return semana(dia(periodo.desde, mas: -364))
        case .finDeSemana: return finDeSemana(dia(periodo.desde, mas: -364))
        case .mes: return mes(mesDesde.desplazado(-12))
        case .trimestre: return trimestre(año: año - 1, numero: (mesDesde.numero - 1) / 3 + 1)
        case .semestre: return semestre(año: año - 1, numero: mesDesde.numero <= 6 ? 1 : 2)
        case .año: return self.año(año - 1)
        case .temporada(let temporada):
            return self.temporada(temporada, año: (temporada == .invierno ? año + 1 : año) - 1)
        case .fiesta(let fiesta): return self.fiesta(fiesta, año: año - 1)
        case .fechas:
            let desde = calendario.date(byAdding: .year, value: -1, to: periodo.desde) ?? periodo.desde
            let hasta = calendario.date(byAdding: .year, value: -1, to: periodo.hasta) ?? periodo.hasta
            return fechas(desde: desde, hasta: hasta)
        case .meses:
            let ultimo = Mes(contiene: periodo.hasta.addingTimeInterval(-1), calendario: calendario)
            return meses(mesDesde.desplazado(-12), ultimo.desplazado(-12))
        case .media: return periodo
        }
    }

    /// Lo mismo que `haceUnAño`, hacia delante: el mismo periodo un año después.
    public func dentroDeUnAño(_ periodo: Periodo) -> Periodo {
        let mesDesde = Mes(contiene: periodo.desde, calendario: calendario)
        let año = calendario.component(.year, from: periodo.desde)
        switch periodo.clase {
        case .dia: return dia(calendario.date(byAdding: .year, value: 1, to: periodo.desde) ?? periodo.desde)
        case .semana: return semana(dia(periodo.desde, mas: 364))
        case .finDeSemana: return finDeSemana(dia(periodo.desde, mas: 364))
        case .mes: return mes(mesDesde.desplazado(12))
        case .trimestre: return trimestre(año: año + 1, numero: (mesDesde.numero - 1) / 3 + 1)
        case .semestre: return semestre(año: año + 1, numero: mesDesde.numero <= 6 ? 1 : 2)
        case .año: return self.año(año + 1)
        case .temporada(let temporada):
            return self.temporada(temporada, año: (temporada == .invierno ? año + 1 : año) + 1)
        case .fiesta(let fiesta): return self.fiesta(fiesta, año: año + 1)
        case .fechas:
            let desde = calendario.date(byAdding: .year, value: 1, to: periodo.desde) ?? periodo.desde
            let hasta = calendario.date(byAdding: .year, value: 1, to: periodo.hasta) ?? periodo.hasta
            return fechas(desde: desde, hasta: hasta)
        case .meses:
            let ultimo = Mes(contiene: periodo.hasta.addingTimeInterval(-1), calendario: calendario)
            return meses(mesDesde.desplazado(12), ultimo.desplazado(12))
        case .media: return periodo
        }
    }

    /// Cortado a los primeros `dias` días: para comparar «a estas alturas».
    public func recortado(_ periodo: Periodo, dias: Int) -> Periodo {
        var copia = periodo
        copia.hasta = min(periodo.hasta, dia(periodo.desde, mas: max(dias, 1)))
        return copia
    }

    // MARK: Fiestas móviles

    /// Domingo de Pascua (algoritmo gregoriano anónimo).
    static func domingoDePascua(_ año: Int, reloj: RelojDePeriodos) -> Date {
        let a = año % 19, b = año / 100, c = año % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let mes = (h + l - 7 * m + 114) / 31
        let dia = (h + l - 7 * m + 114) % 31 + 1
        return reloj.fecha(año, mes, dia) ?? reloj.hoy
    }

    /// La última vez que empezó esa temporada (la actual si ya ha empezado).
    func ultima(_ temporada: Temporada) -> Periodo {
        let candidata = self.temporada(temporada, año: temporada == .invierno ? añoActual + 1 : añoActual)
        return candidata.desde <= hoy ? candidata : self.temporada(temporada, año: (temporada == .invierno ? añoActual + 1 : añoActual) - 1)
    }

    /// «Esta Navidad»: la que está en curso o, si no hay ninguna, la más cercana a hoy, ya
    /// pasada o por llegar. En enero es la que empezó en diciembre, no la del año que entra.
    func masCercana(_ fiesta: Fiesta) -> Periodo {
        let candidatas = [añoActual - 1, añoActual, añoActual + 1].map { self.fiesta(fiesta, año: $0) }
        if let enCurso = candidatas.first(where: { $0.contiene(hoy) }) { return enCurso }
        func distancia(_ periodo: Periodo) -> TimeInterval {
            hoy < periodo.desde ? periodo.desde.timeIntervalSince(hoy) : hoy.timeIntervalSince(periodo.hasta)
        }
        return candidatas.min { distancia($0) < distancia($1) } ?? candidatas[1]
    }

    /// La última vez que empezó esa fiesta (la actual si ya ha empezado).
    func ultima(_ fiesta: Fiesta) -> Periodo {
        let candidata = self.fiesta(fiesta, año: añoActual)
        return candidata.desde <= hoy ? candidata : self.fiesta(fiesta, año: añoActual - 1)
    }
}
