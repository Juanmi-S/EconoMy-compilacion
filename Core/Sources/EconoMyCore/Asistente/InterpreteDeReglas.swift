import Foundation

/// Entiende las preguntas más habituales con reglas. Es lo que usa Emy sin Apple Intelligence
/// (y lo que prueban los tests); con ella, el modelo rellena la misma `Consulta`.
public enum InterpreteDeReglas {

    /// Otras formas de nombrar las categorías iniciales.
    static let sinonimos: [String: [String]] = [
        "supermercado": ["super", "la compra", "comida", "alimentacion"],
        "restaurantes": ["restaurante", "comer fuera", "cenas", "bares", "cafeteria"],
        "transporte": ["gasolina", "coche", "tren", "metro", "autobus"],
        "suministros": ["luz", "electricidad", "agua", "gas", "internet"],
        "vivienda": ["alquiler", "hipoteca", "casa"],
        "suscripciones": ["suscripcion", "netflix", "spotify"],
        "ocio": ["cine", "conciertos"],
        "salud": ["farmacia", "medico"],
        "gastos de casa": ["cuenta compartida", "conjunta"],
    ]

    public static func interpretar(
        _ pregunta: String,
        categorias: [String],
        comercios: [String],
        anterior: Consulta? = nil,
        alias: [String: String] = [:],
        hoy: Date = .now,
        calendario: Calendar = .madrid
    ) -> Consulta {
        // Lo que la pregunta anterior llamó «ayer» o «la semana pasada» se cuenta desde hoy.
        let anterior = anterior?.alDia(hoy: hoy, calendario: calendario)
        let sinSignos = pregunta.map { "¿?¡!,.;:«»\"'".contains($0) ? " " : String($0) }.joined()
        if let aprendida = aprendizaje(en: sinSignos, categorias: categorias, comercios: comercios) {
            return aprendida
        }
        // Lo que el usuario ya enseñó: «el súper» se lee como «supermercado».
        var conAlias = " " + Texto.plegado(sinSignos) + " "
        for (nombre, destino) in alias.sorted(by: { $0.key.count > $1.key.count }) where !nombre.isEmpty {
            conAlias = conAlias.replacingOccurrences(of: " \(Texto.plegado(nombre)) ", with: " \(Texto.plegado(destino)) ")
        }

        // Primero los comercios y las categorías, por palabras enteras. Los comercios se quitan
        // del texto antes de leer lo demás: «Ahorramas» no es ahorro ni «Media Markt» una media.
        let nombrados = menciones(en: conAlias, original: sinSignos, categorias: categorias, comercios: comercios)
        let sujetos = nombrados.sujetos
        let texto = nombrados.sinComercios
        let palabras = texto.split(separator: " ")

        /// Alguna palabra empieza por uno de los trozos (o es esa palabra, si acaba en espacio).
        func dice(_ trozos: String...) -> Bool {
            trozos.contains { trozo in texto.contains(" " + String(trozo.drop(while: { $0 == " " }))) }
        }

        let lecturas = LectorDePeriodos.leer(texto, hoy: hoy, calendario: calendario)
        let periodos = lecturas.map { PeriodoConsulta($0) }
        let periodo = periodos.first ?? .sinIndicar
        let comercio = sujetos.first?.comercio
        let categoria = sujetos.first?.categoria
        let cobro = hablaDeCobrar(palabras)
        let ahorro = hablaDeAhorro(palabras)
        let medida: MedidaComparacion = dice("ingres", " gane ", " gano ") || cobro ? .ingresos : ahorro ? .ahorro : .gasto

        // «Compáralo con septiembre», «¿y con mi media?», «¿y en Carrefour?» después de una
        // comparación o de un gasto: el otro lado cambia y el resto se queda.
        if let anterior, let seguida = comparacionSeguida(
            anterior: anterior, texto: texto, periodos: periodos, sujetos: sujetos) {
            return seguida
        }

        // «más … que» («¿ahorré más este año que el anterior?»), pero no «¿en qué gasto más?».
        let masQue = [" mas ", " menos "].contains { palabra in
            texto.range(of: palabra).map { texto[$0.upperBound...].contains(" que ") || texto[$0.upperBound...].hasPrefix("que ") } ?? false
        }
        let comparacion = masQue
            || dice("compar", " frente a ", " vs ", " versus ", " respecto ", " diferencia", " que en ", " igual que ",
                    " lo mismo que ", " mas de lo ", " menos de lo ", " o en ", " en relacion ", " contra ")
            || periodos.count >= 2 || sujetos.count >= 2

        let tipo: TipoConsulta
        if dice(" hola ", " buenas ", " buenos dias ", " hey ") && texto.count < 30 {
            tipo = .saludo
        } else if dice("gracias") {
            tipo = .agradecimiento
        } else if dice("invert", " accion", " bolsa ", "bitcoin", "cripto", "fondos de inversion", "deberia comprar")
                    || (dice("prestamo") && dice("deberia", "conviene", "recomiend", "aconsej", "pedir", "merece", "interesa")) {
            // Pedir consejo sobre un préstamo queda fuera; preguntar cuánto se pagó de él, no.
            tipo = .fueraDeAlcance
        } else if dice("consejo", "aconsej", "recomiend", "recomendacion", "tendencia", "sugerencia", "puedo ahorrar",
                       "podria ahorrar", "ahorrar mas", "como ahorro", "donde ahorro", "en que ahorro", "recortar",
                       "reducir gasto", "gastar menos", "que puedo mejorar", "mejorar mis", "hago mal") {
            return Consulta(tipo: .consejos, categoria: categoria, comercio: comercio)
        } else if dice("resum") {
            tipo = .resumen
        } else if dice("reembols", "devoluc", "devolv", "devuelt") {
            tipo = .devoluciones
        } else if comparacion {
            return comparar(periodos: periodos, sujetos: sujetos, medida: medida)
        } else if dice("presupuesto", "me queda", "limite") {
            tipo = .presupuesto
        } else if dice("recurrente", "recibo", "suscripciones tengo", "proxim", "se cobra", "cargos", "pagos fijos")
                    || (dice("esta semana") && !dice("gast", "pague", "compr", "ingres")) {
            tipo = .recurrentes
        } else if ahorro {
            tipo = .ahorro
        } else if dice("patrimonio", "cuanto tengo", "dinero tengo") {
            tipo = .patrimonio
        } else if dice(" en que ", " donde ", "mas gast", "categoria") && categoria == nil && comercio == nil {
            tipo = .principales
        } else if dice("ingres", "nomina", " gane ") || cobro {
            tipo = .ingresos
        } else if dice("gast", "pague", "cuanto", "cuesta") || categoria != nil || comercio != nil {
            tipo = .gasto
        } else if let anterior, texto.hasPrefix(" y ") {
            // «¿Y en septiembre?»: la misma pregunta con otro periodo, categoría o comercio.
            var seguida = Consulta(tipo: anterior.tipo, periodo: periodo, categoria: categoria, comercio: comercio)
            if anterior.tipo == .gasto, sujetos.isEmpty {
                seguida.desconocido = objetoDesconocido(en: texto, original: sinSignos, lecturas: lecturas, seguimiento: true)
            }
            return seguida.siguiendo(anterior)
        } else {
            tipo = .desconocida
        }

        var consulta = Consulta(tipo: tipo, periodo: periodo, categoria: categoria, comercio: comercio)
        if tipo == .gasto, sujetos.isEmpty {
            // «¿Cuánto gasté en zapatos?»: algo que no es una categoría ni un comercio suyo.
            consulta.desconocido = objetoDesconocido(
                en: texto, original: sinSignos, lecturas: lecturas, seguimiento: anterior != nil && texto.hasPrefix(" y "))
        }
        if let anterior, texto.hasPrefix(" y "), tipo == anterior.tipo {
            return consulta.siguiendo(anterior)
        }
        return consulta
    }

    // MARK: Palabras

    /// «Cobré», «he cobrado», «lo que cobro»: lo que ingreso yo. «Me cobraron», «me han
    /// cobrado», «se cobra»: lo que me cobran a mí, que es un gasto. Y también cuando quien cobra
    /// es un comercio (en `palabras` va como «§», que es como `menciones` lo deja): «¿cuánto
    /// cobró Vodafone?», «¿Vodafone cobró más?». Sin tildes «cobró» y «cobro» son la misma
    /// palabra, así que lo que decide es que el comercio vaya pegado al verbo: «cobré en Zara» o
    /// «cobré de Nómina» siguen siendo ingresos.
    static func hablaDeCobrar(_ palabras: [Substring]) -> Bool {
        let propias: Set<Substring> = ["cobre", "cobro", "cobrado", "cobramos", "cobraba", "cobrare", "cobrando"]
        let ajenas: Set<Substring> = ["me", "nos", "te", "se", "le", "les", "han", "ha"]
        for (posicion, palabra) in palabras.enumerated() where propias.contains(palabra) {
            if palabras[max(0, posicion - 2)..<posicion].contains(where: ajenas.contains) { continue }
            let antes: Substring? = posicion > 0 ? palabras[posicion - 1] : nil
            let despues: Substring? = posicion + 1 < palabras.count ? palabras[posicion + 1] : nil
            if antes == "§" || despues == "§" { continue }
            return true
        }
        return false
    }

    /// «Ahorro», «ahorré», «ahorrado», «ahorrar»... pero no «Ahorramas».
    static func hablaDeAhorro(_ palabras: [Substring]) -> Bool {
        let terminaciones: Set<Substring> = [
            "o", "os", "e", "es", "a", "as", "ar", "ado", "ados", "ando", "amos", "aba", "abas", "an", "en", "are",
            "aria", "aste", "aron", "arlo", "arme", "ais",
        ]
        return palabras.contains { $0.hasPrefix("ahorr") && terminaciones.contains($0.dropFirst(5)) }
    }

    /// Lo que la pregunta nombra después del verbo («gasté en zapatos», «pagué del préstamo»)
    /// y no es un periodo ni una palabra corriente. `nil` si no nombra nada. En una pregunta
    /// de seguimiento vale también lo que sigue a la «y» («¿y en zapatos?»).
    static func objetoDesconocido(
        en texto: String, original: String, lecturas: [LectorDePeriodos.Lectura], seguimiento: Bool
    ) -> String? {
        let palabras = LectorDePeriodos.palabras(de: texto)
        let dePeriodo = Set(lecturas.flatMap { Array($0.palabras) })
        let verbos: Set<String> = [
            "gaste", "gasto", "gastado", "gastamos", "gastando", "gastaba", "pague", "pago", "pagado", "pagamos",
            "pagando", "deje", "dejado", "fue", "ido", "va", "costo", "costado", "cuesta",
        ]
        let preposiciones: Set<String> = ["en", "de", "del", "por", "a", "al", "con"]
        let articulos: Set<String> = ["el", "la", "los", "las", "un", "una", "unos", "unas", "mi", "mis", "tu", "tus"]
        func esNombre(_ posicion: Int) -> Bool {
            let palabra = palabras[posicion]
            return !dePeriodo.contains(posicion) && palabra.count >= 2 && palabra.allSatisfy(\.isLetter)
                && !palabrasCorrientes.contains(palabra) && !preposiciones.contains(palabra) && !articulos.contains(palabra)
        }

        var puntos = palabras.indices.filter { verbos.contains(palabras[$0]) }
        if seguimiento, palabras.first == "y" { puntos.insert(0, at: 0) }
        for punto in puntos {
            var i = punto + 1
            while i < palabras.count {
                if dePeriodo.contains(i) {
                    i += 1
                    continue
                }
                guard preposiciones.contains(palabras[i]) else { break }
                i += 1
                while i < palabras.count, articulos.contains(palabras[i]) { i += 1 }
                if i < palabras.count, dePeriodo.contains(i) { continue }
                var fin = i
                while fin < palabras.count, fin - i < 3, esNombre(fin) { fin += 1 }
                guard fin > i else { break }
                // Tal como lo escribió, con sus tildes, si las palabras casan una a una.
                let escritas = LectorDePeriodos.sinSignos(original).split(whereSeparator: \.isWhitespace)
                if escritas.count == palabras.count { return escritas[i..<fin].joined(separator: " ") }
                return palabras[i..<fin].joined(separator: " ")
            }
        }
        return nil
    }

    /// Palabras que siguen a una preposición sin nombrar nada: «en total», «por favor», «de más».
    static let palabrasCorrientes: Set<String> = [
        "total", "todo", "toda", "todos", "todas", "favor", "general", "serio", "realidad", "verdad", "cierto",
        "momento", "conjunto", "mas", "menos", "cada", "este", "esta", "estos", "estas", "ese", "esa", "eso", "esto",
        "que", "cual", "lo", "mes", "meses", "ano", "anos", "semana", "semanas", "dia", "dias", "hoy", "ayer",
        "manana", "ahora", "fin", "finde", "vez", "veces", "y", "o", "ni", "pero", "como", "cuando", "donde",
        "cuanto", "me", "yo", "se", "he", "ha", "euros", "euro", "dinero", "cuenta", "media", "promedio",
        "comparacion", "cambio", "concreto", "particular", "resumen", "parte", "principio", "golpe", "nada", "algo",
        "gastos", "gasto", "compras", "pagos", "cosas",
    ]

    /// «Cuando digo X me refiero a Y» (o «quiero decir», «es»): X es un alias de la categoría
    /// o el comercio Y. Si Y no es ninguno, la consulta va sin destino.
    static func aprendizaje(en texto: String, categorias: [String], comercios: [String]) -> Consulta? {
        guard let expresion = try? NSRegularExpression(
                pattern: "cuando digo (.+?) (?:me refiero a|quiero decir|es) (.+)", options: [.caseInsensitive]),
              let coincidencia = expresion.firstMatch(in: texto, range: NSRange(texto.startIndex..., in: texto)),
              let rangoAlias = Range(coincidencia.range(at: 1), in: texto),
              let rangoDestino = Range(coincidencia.range(at: 2), in: texto)
        else { return nil }
        let alias = texto[rangoAlias].split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let destino = " " + Texto.plegado(String(texto[rangoDestino])) + " "
        guard !alias.isEmpty else { return nil }
        if let categoria = categorias.first(where: { destino.contains(" " + Texto.plegado($0) + " ") })
            ?? categoriaMencionada(en: destino, categorias: categorias) {
            return Consulta(tipo: .aprender, categoria: categoria, alias: alias)
        }
        if let comercio = comercios.first(where: { destino.contains(" " + Texto.plegado($0) + " ") }) {
            return Consulta(tipo: .aprender, comercio: comercio, alias: alias)
        }
        return Consulta(tipo: .aprender, alias: alias)
    }

    /// Los periodos que nombra la pregunta, en orden. Los de siempre («este mes», «octubre»,
    /// «este año») se guardan como antes; el resto, con sus fechas.
    public static func periodos(en texto: String, hoy: Date, calendario: Calendar = .madrid) -> [PeriodoConsulta] {
        LectorDePeriodos.leer(texto, hoy: hoy, calendario: calendario).map { PeriodoConsulta($0) }
    }

    /// Una categoría o un comercio nombrado en la pregunta.
    struct Sujeto: Equatable {
        var categoria: String?
        var comercio: String?
    }

    /// Lo que nombra la pregunta y el texto sin los comercios nombrados.
    struct Menciones {
        var sujetos: [Sujeto]
        var sinComercios: String
    }

    /// Los comercios y las categorías que nombra la pregunta, en el orden en que aparecen, por
    /// palabras enteras. Si nombra comercios, solo cuentan ellos («el súper de Mercadona» es
    /// Mercadona). `original` es la pregunta con sus mayúsculas: un comercio que se llama como
    /// una palabra corriente («Total», «Casa») solo cuenta escrito con mayúscula.
    static func menciones(en texto: String, original: String, categorias: [String], comercios: [String]) -> Menciones {
        /// Un trozo del texto que nombra algo; `prioridad` 0 gana a 1 si se pisan.
        struct Mencion {
            let sujeto: Sujeto
            let rango: Range<String.Index>
            let prioridad: Int
        }
        /// Dónde aparece `nombre` con palabras enteras (con el espacio de delante).
        func entero(_ nombre: String) -> Range<String.Index>? {
            guard !nombre.isEmpty, let rango = texto.range(of: " \(nombre) ") else { return nil }
            return rango.lowerBound..<texto.index(before: rango.upperBound)
        }
        func sinSolapes(_ menciones: [Mencion]) -> [Sujeto] {
            var aceptadas: [Mencion] = []
            let orden = menciones.sorted {
                ($0.prioridad, texto.distance(from: $1.rango.lowerBound, to: $1.rango.upperBound))
                    < ($1.prioridad, texto.distance(from: $0.rango.lowerBound, to: $0.rango.upperBound))
            }
            for mencion in orden where !aceptadas.contains(where: { $0.rango.overlaps(mencion.rango) })
                && !aceptadas.contains(where: { $0.sujeto == mencion.sujeto }) {
                aceptadas.append(mencion)
            }
            return aceptadas.sorted { $0.rango.lowerBound < $1.rango.lowerBound }.prefix(2).map(\.sujeto)
        }

        // Palabras escritas con mayúscula inicial (no todo en mayúsculas) que no abren la frase.
        let conMayuscula = Set(original.split(whereSeparator: \.isWhitespace).dropFirst()
            .filter { $0.first?.isUppercase == true && $0.dropFirst().contains(where: \.isLowercase) }
            .map { Texto.plegado(String($0)) })
        let corrientes = palabrasDeEmy.union(categorias.map(Texto.plegado))

        var sinComercios = texto
        var deComercios: [Mencion] = []
        for nombre in comercios.sorted(by: { $0.count > $1.count }) {
            let plegado = Texto.plegado(nombre)
            guard nombre.count > 3, !["nomina", "intereses"].contains(plegado), let rango = entero(plegado) else { continue }
            if corrientes.contains(plegado), !conMayuscula.contains(plegado) { continue }
            deComercios.append(Mencion(sujeto: Sujeto(comercio: nombre), rango: rango, prioridad: 0))
            sinComercios = sinComercios.replacingOccurrences(of: " \(plegado) ", with: " § ")
        }
        if !deComercios.isEmpty { return Menciones(sujetos: sinSolapes(deComercios), sinComercios: sinComercios) }

        // Primero el nombre completo (también en plural), luego los sinónimos («la compra» es
        // Supermercado, no Compras) y por último el nombre en singular («restaurante»).
        var menciones: [Mencion] = []
        for nombre in categorias {
            let plegado = Texto.plegado(nombre)
            let sujeto = Sujeto(categoria: nombre)
            for forma in [plegado, plegado + "s", plegado + "es"] {
                if let rango = entero(forma) { menciones.append(Mencion(sujeto: sujeto, rango: rango, prioridad: 0)) }
            }
            for sinonimo in sinonimos[plegado] ?? [] {
                for forma in [sinonimo, sinonimo + "s"] {
                    if let rango = entero(forma) { menciones.append(Mencion(sujeto: sujeto, rango: rango, prioridad: 1)) }
                }
            }
            if let singular = singular(plegado), let rango = entero(singular) {
                menciones.append(Mencion(sujeto: sujeto, rango: rango, prioridad: 2))
            }
        }
        return Menciones(sujetos: sinSolapes(menciones), sinComercios: texto)
    }

    /// «restaurantes» → «restaurante»; `nil` si no cambia o queda demasiado corto.
    static func singular(_ plegado: String) -> String? {
        let singular = plegado.hasSuffix("es") ? String(plegado.dropLast(2))
            : plegado.hasSuffix("s") ? String(plegado.dropLast()) : plegado
        return singular.count > 3 && singular != plegado ? singular : nil
    }

    /// Palabras que Emy entiende por sí mismas: un comercio que se llame así necesita mayúscula.
    static let palabrasDeEmy: Set<String> = Set(sinonimos.values.flatMap { $0 }).union([
        "total", "media", "ahorro", "ahorros", "gasto", "gastos", "ingreso", "ingresos", "resumen", "normal",
        "presupuesto", "presupuestos", "consejo", "consejos", "patrimonio", "dinero", "hoy", "ayer", "mes", "semana",
        "compra", "compras", "bolsa", "black friday", "navidad", "verano", "invierno", "primavera", "otono",
    ])

    /// La comparación que entendió Apple Intelligence (qué se compara y de qué). Los periodos
    /// los lee siempre el código, no el modelo.
    public static func comparacion(
        pregunta: String, hoy: Date = .now,
        primera: (categoria: String?, comercio: String?), segunda: (categoria: String?, comercio: String?),
        medida: MedidaComparacion
    ) -> Consulta {
        let sujetos = [primera, segunda]
            .filter { $0.categoria != nil || $0.comercio != nil }
            .map { Sujeto(categoria: $0.categoria, comercio: $0.categoria == nil ? $0.comercio : nil) }
        return comparar(periodos: periodos(en: pregunta, hoy: hoy), sujetos: sujetos, medida: medida)
    }

    /// Una comparación con lo que dice la pregunta. Una media va siempre detrás («¿gasto más
    /// de lo normal?» compara este mes con la media).
    static func comparar(periodos: [PeriodoConsulta], sujetos: [Sujeto], medida: MedidaComparacion) -> Consulta {
        func esMedia(_ periodo: PeriodoConsulta) -> Bool {
            if case let .libre(valor, _) = periodo { return valor.esMedia }
            return false
        }
        var lista = periodos
        if lista.count >= 2, esMedia(lista[0]), !esMedia(lista[1]) { lista.swapAt(0, 1) }
        if lista.count == 1, esMedia(lista[0]) { lista.insert(.sinIndicar, at: 0) }
        let primero = sujetos.first
        let segundo = sujetos.count > 1 ? sujetos[1] : nil
        let frente = LadoComparado(
            periodo: lista.count > 1 ? lista[1] : .sinIndicar, categoria: segundo?.categoria, comercio: segundo?.comercio)
        return Consulta(
            tipo: .comparar, periodo: lista.first ?? .sinIndicar, categoria: primero?.categoria,
            comercio: primero?.comercio, frente: frente, medida: medida)
    }

    /// «Compáralo con septiembre», «¿y con mi media?», «¿y en Carrefour?» tras una comparación,
    /// o «compáralo con octubre» tras un gasto. `nil` si la pregunta no sigue a la anterior.
    static func comparacionSeguida(anterior: Consulta, texto: String, periodos: [PeriodoConsulta], sujetos: [Sujeto]) -> Consulta? {
        let pideComparar = ["comparalo", "comparala", "comparamelo", "comparame", "y con ", "y frente a", "y contra"]
            .contains { texto.contains($0) }
        let sigue = texto.hasPrefix(" y ") || pideComparar
        guard sigue, anterior.tipo == .comparar || (pideComparar && [.gasto, .ingresos, .ahorro, .principales].contains(anterior.tipo))
        else { return nil }
        guard !periodos.isEmpty || !sujetos.isEmpty else { return nil }

        var consulta: Consulta
        if anterior.tipo == .comparar {
            consulta = anterior
        } else {
            let medida: MedidaComparacion = anterior.tipo == .ingresos ? .ingresos : anterior.tipo == .ahorro ? .ahorro : .gasto
            consulta = Consulta(
                tipo: .comparar, periodo: anterior.periodo, categoria: anterior.categoria, comercio: anterior.comercio,
                frente: LadoComparado(), medida: medida)
        }
        var frente = consulta.frente ?? LadoComparado()
        let dosSujetos = frente.categoria != nil || frente.comercio != nil
        if periodos.count >= 2 {
            consulta.periodo = periodos[0]
            frente.periodo = periodos[1]
        } else if let periodo = periodos.first {
            if dosSujetos && anterior.tipo == .comparar && !pideComparar {
                // Dos comercios en otro periodo: «¿y el mes pasado?».
                consulta.periodo = periodo
                frente.periodo = .sinIndicar
            } else {
                frente.periodo = periodo
            }
        }
        if sujetos.count >= 2 {
            consulta.categoria = sujetos[0].categoria
            consulta.comercio = sujetos[0].comercio
            frente.categoria = sujetos[1].categoria
            frente.comercio = sujetos[1].comercio
        } else if let sujeto = sujetos.first {
            if pideComparar || dosSujetos {
                frente.categoria = sujeto.categoria
                frente.comercio = sujeto.comercio
            } else {
                consulta.categoria = sujeto.categoria
                consulta.comercio = sujeto.comercio
            }
        }
        consulta.frente = frente
        return consulta
    }

    /// La categoría del usuario que nombra la pregunta: por su nombre (también en plural y en
    /// singular) o por un sinónimo de las categorías iniciales, siempre con palabras enteras.
    static func categoriaMencionada(en texto: String, categorias: [String]) -> String? {
        func dice(_ forma: String) -> Bool { texto.contains(" \(forma) ") }
        // Primero el nombre completo, luego los sinónimos («la compra» es Supermercado, no
        // Compras) y por último el nombre en singular («restaurante»).
        if let nombre = categorias.first(where: { nombre in
            let plegado = Texto.plegado(nombre)
            return dice(plegado) || dice(plegado + "s") || dice(plegado + "es")
        }) {
            return nombre
        }
        for nombre in categorias {
            let sinonimos = sinonimos[Texto.plegado(nombre)] ?? []
            if sinonimos.contains(where: { dice($0) || dice($0 + "s") }) { return nombre }
        }
        return categorias.first { nombre in singular(Texto.plegado(nombre)).map(dice) ?? false }
    }
}
