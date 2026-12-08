import Foundation

/// Lo que se saca de una frase como «45 € cena con amigos ayer».
public struct ApunteLeido: Equatable, Sendable {
    /// Siempre en positivo; `nil` si la frase no dice una cifra.
    public var importe: Decimal?
    public var esIngreso: Bool
    public var fecha: Date
    /// Lo que queda de la frase al quitar el importe, la fecha y la cuenta. Puede estar vacío.
    public var comercio: String
    /// El nombre de una de las cuentas que se le dieron, si la frase la nombra.
    public var cuenta: String?

    public init(importe: Decimal?, esIngreso: Bool, fecha: Date, comercio: String, cuenta: String? = nil) {
        self.importe = importe
        self.esIngreso = esIngreso
        self.fecha = fecha
        self.comercio = comercio
        self.cuenta = cuenta
    }
}

/// Lee una frase con reglas fijas, sin modelo de lenguaje: es lo que usa «Apuntar» cuando no
/// hay Apple Intelligence. Entiende menos que el modelo (no pone categoría ni lee cifras
/// escritas con letras), pero lo que entiende lo entiende siempre igual.
public enum InterpreteDeApuntes {

    public static func leer(
        _ texto: String, hoy: Date, cuentas: [String] = [], calendario: Calendar = .madrid
    ) -> ApunteLeido {
        var palabras = texto.split(whereSeparator: \.isWhitespace).map { Palabra(String($0)) }

        let cuenta = quitarCuenta(de: &palabras, cuentas: cuentas)
        let fecha = quitarFecha(de: &palabras, hoy: hoy, calendario: calendario) ?? hoy
        let importe = quitarImporte(de: &palabras)
        let quedan = palabras.filter { !$0.usada }
        let esIngreso = hablaDeUnIngreso(quedan.map(\.plegada))

        return ApunteLeido(
            importe: importe, esIngreso: esIngreso, fecha: fecha, comercio: nombre(de: quedan), cuenta: cuenta)
    }

    // MARK: Palabras

    struct Palabra {
        /// Como se escribió, sin la puntuación de los lados.
        let texto: String
        /// Para comparar: sin mayúsculas ni tildes.
        let plegada: String
        var usada = false

        init(_ original: String) {
            let puntuacion = CharacterSet(charactersIn: ",.;:!?¿¡«»\"'()")
            texto = original.trimmingCharacters(in: puntuacion)
            plegada = Texto.plegado(texto)
        }
    }

    private static let articulos: Set<String> = ["el", "la", "los", "las", "mi", "mis", "un", "una"]
    private static let monedas: Set<String> = ["€", "eur", "euro", "euros"]

    // MARK: Cuenta

    /// «…con la tarjeta Ahorro», «…en Ahorro»: solo cuenta si va detrás de una preposición,
    /// para que «nómina 1500» siga siendo un ingreso aunque haya una cuenta llamada Nómina.
    private static func quitarCuenta(de palabras: inout [Palabra], cuentas: [String]) -> String? {
        let preposiciones: Set<String> = ["con", "en", "desde", "de", "a"]
        let relleno = articulos.union(["cuenta", "tarjeta"])
        // Las de nombre más largo primero: «Ahorro viaje» antes que «Ahorro».
        let ordenadas = cuentas.sorted { $0.count > $1.count }
        for cuenta in ordenadas {
            let partes = Texto.plegado(cuenta).split(separator: " ").map(String.init)
            guard !partes.isEmpty, palabras.count >= partes.count else { continue }
            for inicio in 0...(palabras.count - partes.count) {
                let tramo = palabras[inicio..<(inicio + partes.count)]
                guard tramo.map(\.plegada) == partes else { continue }
                // Hacia atrás: artículos y «cuenta» o «tarjeta», y antes una preposición.
                var i = inicio - 1
                while i >= 0, relleno.contains(palabras[i].plegada) { i -= 1 }
                guard i >= 0, preposiciones.contains(palabras[i].plegada) else { continue }
                for posicion in i..<(inicio + partes.count) { palabras[posicion].usada = true }
                return cuenta
            }
        }
        return nil
    }

    // MARK: Fecha

    private static let diasDeLaSemana: [String: Int] = [
        "domingo": 1, "lunes": 2, "martes": 3, "miercoles": 4, "jueves": 5, "viernes": 6, "sabado": 7,
    ]

    private static func quitarFecha(de palabras: inout [Palabra], hoy: Date, calendario: Calendar) -> Date? {
        func hace(_ dias: Int) -> Date { calendario.date(byAdding: .day, value: -dias, to: hoy) ?? hoy }
        /// Marca como usadas esas posiciones y, delante, «el», «del» o «día».
        func usar(_ posiciones: ClosedRange<Int>) {
            for posicion in posiciones { palabras[posicion].usada = true }
            var i = posiciones.lowerBound - 1
            while i >= 0, !palabras[i].usada, ["el", "del", "dia", "al"].contains(palabras[i].plegada) {
                palabras[i].usada = true
                i -= 1
            }
        }

        for (i, palabra) in palabras.enumerated() where !palabra.usada {
            let plegada = palabra.plegada
            let siguientes = palabras[(i + 1)...].prefix(4).map { $0.usada ? "" : $0.plegada }

            if plegada == "hoy" { usar(i...i); return hoy }
            if plegada == "ayer" { usar(i...i); return hace(1) }
            if plegada == "anteayer" { usar(i...i); return hace(2) }
            if plegada == "antes", siguientes.starts(with: ["de", "ayer"]) { usar(i...(i + 2)); return hace(2) }

            // «el lunes», «el viernes pasado»: el último que ha habido (hoy, si es ese día).
            if let dia = diasDeLaSemana[plegada] {
                let deHoy = calendario.component(.weekday, from: hoy)
                let pasado = siguientes.first == "pasado"
                usar(i...(pasado ? i + 1 : i))
                var atras = (deHoy - dia + 7) % 7
                // «El sábado pasado» dicho en sábado es el de hace una semana, no hoy.
                if atras == 0 && pasado { atras = 7 }
                return hace(atras)
            }

            // «3/11», «03-11-2026».
            if let fecha = fechaConBarras(palabra.texto, hoy: hoy, calendario: calendario) {
                usar(i...i)
                return fecha
            }

            // «3 de noviembre», «3 de noviembre de 2026», «3 noviembre».
            if let dia = Int(plegada), (1...31).contains(dia) {
                let conDe = siguientes.first == "de"
                let nombreDelMes = conDe ? siguientes.dropFirst().first : siguientes.first
                if let nombreDelMes, let mes = numeroDeMes(nombreDelMes) {
                    var fin = i + (conDe ? 2 : 1)
                    var año: Int?
                    let trasElMes = Array(siguientes.dropFirst(conDe ? 2 : 1))
                    if trasElMes.first == "de", trasElMes.count > 1, let leido = Int(trasElMes[1]), (2000...2100).contains(leido) {
                        año = leido
                        fin += 2
                    } else if let leido = trasElMes.first.flatMap({ Int($0) }), (2000...2100).contains(leido) {
                        año = leido
                        fin += 1
                    }
                    if let fecha = diaConcreto(dia: dia, mes: mes, año: año, hoy: hoy, calendario: calendario) {
                        usar(i...fin)
                        return fecha
                    }
                }

                // «el 3», «el día 3»: el de este mes o, si aún no ha llegado, el del anterior.
                // Tiene que ir detrás de «el» o «día» y no ser un importe («el 3 €»).
                let previa = i > 0 && !palabras[i - 1].usada ? palabras[i - 1].plegada : ""
                let esImporte = monedas.contains(siguientes.first ?? "")
                if ["el", "dia"].contains(previa), !esImporte,
                   let fecha = diaConcreto(dia: dia, mes: nil, año: nil, hoy: hoy, calendario: calendario) {
                    usar(i...i)
                    return fecha
                }
            }
        }
        return nil
    }

    private static func numeroDeMes(_ nombre: String) -> Int? {
        if let posicion = Meses.nombres.firstIndex(of: nombre) { return posicion + 1 }
        return nombre == "setiembre" ? 9 : nil
    }

    private static func fechaConBarras(_ texto: String, hoy: Date, calendario: Calendar) -> Date? {
        let separador: Character = texto.contains("/") ? "/" : "-"
        let partes = texto.split(separator: separador, omittingEmptySubsequences: false).map { Int($0) }
        guard partes.count == 2 || partes.count == 3, let dia = partes[0], let mes = partes[1] else { return nil }
        var año: Int?
        if partes.count == 3 {
            guard let leido = partes[2] else { return nil }
            año = leido < 100 ? 2000 + leido : leido
        }
        return diaConcreto(dia: dia, mes: mes, año: año, hoy: hoy, calendario: calendario)
    }

    /// Ese día a mediodía. Sin año (o sin mes), el más reciente que no sea futuro: un apunte
    /// es de algo que ya ha pasado.
    private static func diaConcreto(dia: Int, mes: Int?, año: Int?, hoy: Date, calendario: Calendar) -> Date? {
        guard (1...31).contains(dia), mes.map({ (1...12).contains($0) }) ?? true else { return nil }
        let deHoy = calendario.dateComponents([.year, .month], from: hoy)
        guard let añoDeHoy = deHoy.year, let mesDeHoy = deHoy.month else { return nil }
        let finDeHoy = calendario.date(byAdding: .day, value: 1, to: calendario.startOfDay(for: hoy)) ?? hoy

        func construir(_ año: Int, _ mes: Int) -> Date? {
            let componentes = DateComponents(year: año, month: mes, day: dia, hour: 12)
            guard let fecha = calendario.date(from: componentes),
                  // El 31 de un mes de 30 días no existe: `date(from:)` lo pasaría al mes siguiente.
                  calendario.component(.day, from: fecha) == dia
            else { return nil }
            return fecha
        }

        if let mes, let año {
            guard (2000...2100).contains(año) else { return nil }
            return construir(año, mes)
        }
        if let mes {
            if let fecha = construir(añoDeHoy, mes), fecha < finDeHoy { return fecha }
            return construir(añoDeHoy - 1, mes)
        }
        if let fecha = construir(añoDeHoy, mesDeHoy), fecha < finDeHoy { return fecha }
        return mesDeHoy == 1 ? construir(añoDeHoy - 1, 12) : construir(añoDeHoy, mesDeHoy - 1)
    }

    // MARK: Importe

    /// La primera cifra que lleve el euro al lado; si ninguna lo lleva, la primera cifra.
    private static func quitarImporte(de palabras: inout [Palabra]) -> Decimal? {
        var primera: (posicion: Int, valor: Decimal)?
        for (i, palabra) in palabras.enumerated() where !palabra.usada {
            guard let cifra = leerCifra(palabra.plegada) else { continue }
            let siguiente = i + 1 < palabras.count && !palabras[i + 1].usada ? palabras[i + 1].plegada : ""
            let previa = i > 0 && !palabras[i - 1].usada ? palabras[i - 1].plegada : ""
            if cifra.conMoneda || monedas.contains(siguiente) || previa == "€" {
                palabras[i].usada = true
                if monedas.contains(siguiente) { palabras[i + 1].usada = true }
                if previa == "€" { palabras[i - 1].usada = true }
                return cifra.valor
            }
            if primera == nil { primera = (i, cifra.valor) }
        }
        guard let primera else { return nil }
        palabras[primera.posicion].usada = true
        return primera.valor
    }

    /// «45», «12,50», «45€», «€45», «45euros». En positivo.
    private static func leerCifra(_ plegada: String) -> (valor: Decimal, conMoneda: Bool)? {
        var texto = plegada
        var conMoneda = false
        for moneda in ["euros", "euro", "eur", "€"] where texto.hasSuffix(moneda) && texto.count > moneda.count {
            texto.removeLast(moneda.count)
            conMoneda = true
            break
        }
        if texto.hasPrefix("€"), texto.count > 1 {
            texto.removeFirst()
            conMoneda = true
        }
        // Dicho o dictado, «1.000» y «15.000» son miles: con puntos y grupos de tres cifras, el
        // punto es el de miles (en un campo de la app, `tecleado`, un solo punto es el decimal).
        if texto.wholeMatch(of: /[1-9]\d{0,2}(\.\d{3})+/) != nil {
            texto = texto.replacingOccurrences(of: ".", with: "")
        }
        guard let primero = texto.first, primero.isNumber || primero == "-",
              let valor = LectorDeImportes.tecleado(texto), valor != 0
        else { return nil }
        return (abs(valor), conMoneda)
    }

    // MARK: Ingreso y nombre

    private static let deIngreso: Set<String> = [
        "ingreso", "ingresado", "ingresan", "ingresaron", "cobro", "cobrado", "cobre", "nomina", "sueldo",
        "devolucion", "devuelto", "devuelven", "devolvieron", "reembolso", "reembolsado",
    ]

    private static func hablaDeUnIngreso(_ plegadas: [String]) -> Bool {
        if plegadas.contains(where: deIngreso.contains) { return true }
        // «me han pagado», «me pagaron», «me pagan».
        for (i, palabra) in plegadas.enumerated() where palabra == "me" {
            let resto = plegadas[(i + 1)...].prefix(2)
            if resto.first == "pagaron" || resto.first == "pagan" || Array(resto) == ["han", "pagado"] { return true }
        }
        return false
    }

    /// Lo que se dice para apuntar y no forma parte del nombre.
    private static let alPrincipio: Set<String> = [
        "apunta", "apuntar", "apuntame", "anade", "anadir", "anota", "anotar", "pon", "he", "me", "han", "hemos",
        "gasto", "gaste", "gastado", "pague", "pagado", "pagaron", "pagan", "ingreso", "ingresado", "ingresan",
        "ingresaron", "cobro", "cobre", "cobrado", "devuelto", "devuelven", "devolvieron", "comprado", "compre",
        "de", "del", "en", "por", "para", "a", "al", "un", "una", "el", "la", "los", "las", "y",
    ]
    private static let alFinal: Set<String> = [
        "de", "del", "en", "por", "para", "a", "al", "el", "la", "los", "las", "con", "y", "un", "una",
    ]

    private static func nombre(de palabras: [Palabra]) -> String {
        var quedan = palabras.filter { !$0.texto.isEmpty && !monedas.contains($0.plegada) }
        while let primera = quedan.first, alPrincipio.contains(primera.plegada) { quedan.removeFirst() }
        while let ultima = quedan.last, alFinal.contains(ultima.plegada) { quedan.removeLast() }
        let nombre = quedan.map(\.texto).joined(separator: " ")
        return nombre.prefix(1).uppercased() + nombre.dropFirst()
    }
}
