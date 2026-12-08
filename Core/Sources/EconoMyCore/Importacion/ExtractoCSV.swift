import Foundation

/// Qué columna del CSV es cada dato (posiciones desde 0). El importe va en una columna con
/// signo, en una sin signo más otra que dice si es cargo o abono, o repartido entre cargo y abono.
public struct MapaDeColumnas: Hashable, Codable, Sendable {
    public var fecha: Int
    public var fechaValor: Int?
    public var concepto: Int
    public var importe: Int?
    public var cargo: Int?
    public var abono: Int?
    public var saldo: Int?
    /// Columna que dice si el importe es un cargo o un abono: «D» y «H», «Debe» y «Haber»...
    public var sentido: Int?

    public init(
        fecha: Int, fechaValor: Int? = nil, concepto: Int, importe: Int? = nil,
        cargo: Int? = nil, abono: Int? = nil, saldo: Int? = nil, sentido: Int? = nil
    ) {
        self.fecha = fecha
        self.fechaValor = fechaValor
        self.concepto = concepto
        self.importe = importe
        self.cargo = cargo
        self.abono = abono
        self.saldo = saldo
        self.sentido = sentido
    }
}

/// Las columnas que el usuario va eligiendo a mano para un CSV que la app no reconoce. Hasta
/// que no están la fecha, el concepto y el importe, no hay mapa.
public struct AsignacionDeColumnas: Hashable, Codable, Sendable {
    public var fecha: Int?
    public var concepto: Int?
    /// El importe va en dos columnas, una para los cargos y otra para los abonos.
    public var repartido: Bool
    public var importe: Int?
    public var cargo: Int?
    public var abono: Int?
    public var saldo: Int?

    public init(
        fecha: Int? = nil, concepto: Int? = nil, repartido: Bool = false, importe: Int? = nil,
        cargo: Int? = nil, abono: Int? = nil, saldo: Int? = nil
    ) {
        self.fecha = fecha
        self.concepto = concepto
        self.repartido = repartido
        self.importe = importe
        self.cargo = cargo
        self.abono = abono
        self.saldo = saldo
    }

    /// Para volver a tocar un mapa ya elegido.
    public init(_ mapa: MapaDeColumnas) {
        self.init(
            fecha: mapa.fecha, concepto: mapa.concepto, repartido: mapa.importe == nil, importe: mapa.importe,
            cargo: mapa.cargo, abono: mapa.abono, saldo: mapa.saldo)
    }

    /// El mapa, si están la fecha, el concepto y el importe (o los cargos, o los abonos) y
    /// ninguna columna hace dos papeles.
    public var mapa: MapaDeColumnas? {
        guard let fecha, let concepto else { return nil }
        let delImporte: [Int?] = repartido ? [cargo, abono] : [importe]
        let elegidas = ([fecha, concepto, saldo] + delImporte).compactMap { $0 }
        guard delImporte.contains(where: { $0 != nil }), Set(elegidas).count == elegidas.count else { return nil }
        return MapaDeColumnas(
            fecha: fecha, concepto: concepto, importe: repartido ? nil : importe,
            cargo: repartido ? cargo : nil, abono: repartido ? abono : nil, saldo: saldo)
    }
}

/// Un CSV cuyas columnas no se han reconocido, con lo que hace falta para que el usuario diga
/// cuál es cada una.
public struct TablaPorAsignar: Equatable, Sendable {
    /// La fila de cabeceras: la que va justo antes de la primera fila con una fecha. Vacía si
    /// el archivo empieza directamente por los datos.
    public let cabeceras: [String]
    /// Las primeras filas con datos.
    public let muestra: [[String]]
    /// Cuántas columnas tiene la fila más ancha.
    public let columnas: Int

    /// Lo que identifica el formato: dos archivos con las mismas cabeceras se leen igual. Sin
    /// cabeceras, lo único que se sabe es cuántas columnas trae.
    public var firma: String {
        cabeceras.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
            ? "sin cabeceras|\(columnas)"
            : ExtractoCSV.firma(de: cabeceras)
    }

    /// «Fecha op. (05/11/2026)»: el nombre de la columna y un ejemplo de lo que trae.
    public func etiqueta(_ columna: Int) -> String {
        let nombre = cabeceras.indices.contains(columna) ? cabeceras[columna].trimmingCharacters(in: .whitespaces) : ""
        let ejemplo = muestra.lazy
            .compactMap { $0.indices.contains(columna) ? $0[columna].trimmingCharacters(in: .whitespaces) : nil }
            .first { !$0.isEmpty }
        let titulo = nombre.isEmpty ? "Columna \(columna + 1)" : nombre
        guard let ejemplo, ejemplo != nombre else { return titulo }
        return "\(titulo) (\(ejemplo.prefix(24)))"
    }
}

public enum ErrorExtractoCSV: Error, Equatable {
    case vacio
    /// No se reconocen las columnas: la app puede pedir a Apple Intelligence o al usuario
    /// que diga cuál es cada una a partir de estas cabeceras.
    case columnasNoReconocidas(cabeceras: [String])
    case sinLineas
}

/// Lector de extractos en CSV, el formato que exportan casi todas las bancas online.
/// Detecta el separador (";" en España, porque la coma es el decimal), la fila de cabecera
/// (suele haber líneas con los datos de la cuenta antes), qué columna es cada dato y cómo
/// escribe las cifras el archivo.
public enum ExtractoCSV {

    public static func leer(_ datos: Data, mapa: MapaDeColumnas? = nil) throws -> Extracto {
        guard let texto = texto(de: datos) else { throw ErrorExtractoCSV.vacio }
        return try leer(texto: texto, mapa: mapa)
    }

    /// El texto del archivo: en UTF-8 o, si no lo es, en Latin-1 (como lo exportan algunos bancos).
    public static func texto(de datos: Data) -> String? {
        String(data: datos, encoding: .utf8) ?? String(data: datos, encoding: .isoLatin1)
    }

    /// La fila que se toma por cabecera cuando no se reconocen las columnas.
    private static func cabecerasSinReconocer(_ tabla: [[String]]) -> [String] {
        tabla.first { $0.count > 2 } ?? tabla.first ?? []
    }

    /// Lo que identifica un formato de CSV: sus cabeceras, sin mayúsculas ni tildes.
    public static func firma(de cabeceras: [String]) -> String {
        cabeceras.map { Texto.plegado($0) }.joined(separator: "|")
    }

    /// Lo que hace falta para asignar las columnas a mano: las cabeceras y unas filas de muestra.
    /// `nil` si el archivo está vacío.
    public static func porAsignar(texto: String, filasDeMuestra: Int = 6) -> TablaPorAsignar? {
        let tabla = filas(texto)
        guard !tabla.isEmpty else { return nil }
        // Los datos empiezan en la primera fila que trae una fecha; la cabecera es la de antes.
        // Si ninguna fila trae fecha, se toma por cabecera la primera fila ancha.
        let primeraDeDatos = tabla.firstIndex { fila in fila.contains { FechaBancaria.leer($0) != nil } }
            ?? ((tabla.firstIndex(of: cabecerasSinReconocer(tabla)) ?? 0) + 1)
        let cabeceras = primeraDeDatos > 0 ? tabla[primeraDeDatos - 1] : []
        let muestra = tabla.dropFirst(primeraDeDatos).filter { $0.contains { !$0.isEmpty } }.prefix(filasDeMuestra)
        return TablaPorAsignar(
            cabeceras: cabeceras, muestra: Array(muestra), columnas: tabla.map(\.count).max() ?? cabeceras.count)
    }

    /// Una primera propuesta, por lo que trae cada columna en la muestra: la fecha es la
    /// primera columna de fechas; el importe, la primera de cifras; el concepto, la de texto
    /// más largo. El saldo no se adivina. El usuario corrige lo que no acierte.
    public static func propuesta(para tabla: TablaPorAsignar) -> AsignacionDeColumnas {
        let deMuestra = tabla.muestra
        func valores(_ columna: Int) -> [String] {
            deMuestra.compactMap { fila in
                fila.indices.contains(columna) ? fila[columna].trimmingCharacters(in: .whitespaces) : nil
            }.filter { !$0.isEmpty }
        }
        let columnas = Array(0..<tabla.columnas)
        let fecha = columnas.first { columna in
            let suyos = valores(columna)
            return !suyos.isEmpty && suyos.allSatisfy { FechaBancaria.leer($0) != nil }
        }
        let deCifras = columnas.filter { columna in
            let suyos = valores(columna)
            return columna != fecha && !suyos.isEmpty
                && suyos.allSatisfy { FechaBancaria.leer($0) == nil && LectorDeImportes.decimal(desde: $0) != nil }
        }
        let deTexto = columnas.filter { $0 != fecha && !deCifras.contains($0) && !valores($0).isEmpty }
        let concepto = deTexto.max { a, b in
            valores(a).map(\.count).reduce(0, +) < valores(b).map(\.count).reduce(0, +)
        }
        return AsignacionDeColumnas(fecha: fecha, concepto: concepto, importe: deCifras.first)
    }

    /// Con `mapa`, se usan esas columnas y se lee desde la primera fila con fecha.
    public static func leer(texto: String, mapa: MapaDeColumnas? = nil) throws -> Extracto {
        let tabla = filas(texto)
        guard !tabla.isEmpty else { throw ErrorExtractoCSV.vacio }

        var columnas: MapaDeColumnas
        var primeraFila = 0
        if let mapa {
            columnas = mapa
            // Un mapa elegido a mano no dice si hay una columna de «D» y «H»: se busca igual.
            if columnas.sentido == nil {
                let ancho = tabla.map(\.count).max() ?? 0
                columnas.sentido = columnaDeSentido(
                    cabecera: Array(repeating: "", count: ancho), datos: tabla[...], columnas: columnas)
            }
        } else if let cabecera = tabla.prefix(20).enumerated()
            .lazy.compactMap({ indice, fila in columnasReconocidas(en: fila).map { (indice, $0) } }).first {
            columnas = cabecera.1
            primeraFila = cabecera.0 + 1
            columnas.sentido = columnaDeSentido(
                cabecera: tabla[cabecera.0], datos: tabla.dropFirst(primeraFila), columnas: columnas)
        } else {
            throw ErrorExtractoCSV.columnasNoReconocidas(cabeceras: cabecerasSinReconocer(tabla))
        }
        let datos = tabla.dropFirst(primeraFila)

        // El separador decimal lo decide el archivo entero, no cada cifra por su cuenta: en una
        // columna con «12,50», «1,234» es 1,234 y no 1234.
        let deDinero = [columnas.importe, columnas.cargo, columnas.abono, columnas.saldo].compactMap { $0 }
        let cifras = datos.flatMap { fila in deDinero.filter { fila.indices.contains($0) }.map { fila[$0] } }
        let decimal = LectorDeImportes.separadorDecimal(deColumna: cifras)

        var lineas: [LineaExtracto] = []
        var saltadas = 0
        var redondeadas = 0
        for fila in datos {
            guard let leida = linea(de: fila, columnas: columnas, decimal: decimal) else {
                // Con un mapa elegido a mano se lee desde la primera fila con fecha: lo de
                // antes (los datos de la cuenta, las cabeceras) no son filas que se salten.
                if fila.contains(where: { !$0.isEmpty }), mapa == nil || !lineas.isEmpty { saltadas += 1 }
                continue
            }
            lineas.append(leida.linea)
            if leida.redondeada { redondeadas += 1 }
        }
        guard !lineas.isEmpty else { throw ErrorExtractoCSV.sinLineas }

        // Muchos bancos ponen lo más reciente arriba: se da la vuelta conservando el orden
        // dentro de cada día, y luego se ordena por fecha.
        if alReves(lineas) {
            lineas.reverse()
        }
        lineas = lineas.enumerated()
            .sorted { ($0.element.fecha, $0.offset) < ($1.element.fecha, $1.offset) }
            .map(\.element)

        var extracto = Extracto(desde: lineas.first?.fecha, hasta: lineas.last?.fecha, lineas: lineas)
        if saltadas > 0 {
            extracto.avisos.append(
                saltadas == 1 ? "Se ha saltado 1 fila sin fecha o sin un importe que se entienda."
                    : "Se han saltado \(saltadas) filas sin fecha o sin un importe que se entienda.")
        }
        if redondeadas > 0 {
            extracto.avisos.append(
                redondeadas == 1 ? "1 importe tenía más de dos decimales y se ha redondeado al céntimo."
                    : "\(redondeadas) importes tenían más de dos decimales y se han redondeado al céntimo.")
        }
        if lineas.count >= 2, lineas.allSatisfy({ $0.importe > 0 }) {
            extracto.avisos.append(
                "Todas las transacciones salen como ingresos. Si en el archivo hay gastos, es que no dice cuáles son.")
        }
        if let primera = lineas.first, let saldo = primera.saldo, let final = lineas.last?.saldo {
            let inicial = saldo - primera.importe
            extracto.saldoInicial = inicial
            extracto.saldoFinal = final
            let suma = lineas.reduce(Decimal(0)) { $0 + $1.importe }
            if inicial + suma != final {
                extracto.avisos.append(
                    "Los saldos no cuadran: de \(Dinero.formatear(inicial)) con las transacciones sale \(Dinero.formatear(inicial + suma)) y el banco dice \(Dinero.formatear(final)).")
            }
        }
        return extracto
    }

    private static func linea(
        de fila: [String], columnas: MapaDeColumnas, decimal: Character?
    ) -> (linea: LineaExtracto, redondeada: Bool)? {
        func celda(_ indice: Int?) -> String? {
            guard let indice, fila.indices.contains(indice) else { return nil }
            let valor = fila[indice].trimmingCharacters(in: .whitespaces)
            return valor.isEmpty ? nil : valor
        }
        func cifra(_ indice: Int?) -> Decimal? {
            guard let texto = celda(indice) else { return nil }
            if let decimal { return LectorDeImportes.decimal(desde: texto, separadorDecimal: decimal) }
            return LectorDeImportes.decimal(desde: texto)
        }
        guard let textoFecha = celda(columnas.fecha), let fecha = FechaBancaria.leer(textoFecha) else { return nil }

        let importe: Decimal
        if let valor = cifra(columnas.importe) {
            switch celda(columnas.sentido).map(Texto.plegado) {
            case .some(let sentido) where cargos.contains(sentido): importe = -abs(valor)
            case .some(let sentido) where abonos.contains(sentido): importe = abs(valor)
            default: importe = valor
            }
        } else {
            // Cargo y abono en dos columnas: algunos bancos dejan vacía la que no toca y otros
            // ponen un cero.
            let cargo = cifra(columnas.cargo)
            let abono = cifra(columnas.abono)
            guard cargo != nil || abono != nil else { return nil }
            importe = abs(abono ?? 0) - abs(cargo ?? 0)
        }

        let concepto = (celda(columnas.concepto) ?? "")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let alCentimo = Dinero.redondear(importe)
        let linea = LineaExtracto(
            fecha: fecha,
            fechaValor: celda(columnas.fechaValor).flatMap { FechaBancaria.leer($0) },
            importe: alCentimo,
            concepto: concepto.isEmpty ? "Transacción" : concepto,
            saldo: cifra(columnas.saldo).map(Dinero.redondear))
        return (linea, alCentimo != importe)
    }

    /// ¿Vienen de la más reciente a la más antigua? Lo dicen las fechas y, si todo es del mismo
    /// día, los saldos: cada saldo es el anterior más el importe de su línea.
    private static func alReves(_ lineas: [LineaExtracto]) -> Bool {
        guard let primera = lineas.first, let ultima = lineas.last, lineas.count > 1 else { return false }
        if primera.fecha != ultima.fecha { return primera.fecha > ultima.fecha }
        for (anterior, siguiente) in zip(lineas, lineas.dropFirst()) {
            guard let saldoAnterior = anterior.saldo, let saldoSiguiente = siguiente.saldo else { continue }
            let haciaDelante = saldoAnterior + siguiente.importe == saldoSiguiente
            let haciaAtras = saldoSiguiente + anterior.importe == saldoAnterior
            if haciaDelante != haciaAtras { return haciaAtras }
        }
        return false
    }

    // MARK: Columnas

    private static let palabrasDeCargo = ["cargo", "debe", "salida", "reintegro", "gasto", "debito", "adeudo"]
    private static let palabrasDeAbono = ["abono", "haber", "ingreso", "entrada", "credito"]
    /// Lo que pone una columna de sentido en cada fila.
    private static let cargos: Set<String> = ["d", "debe", "cargo", "debito", "dr", "-"]
    private static let abonos: Set<String> = ["h", "haber", "abono", "credito", "cr", "+"]

    /// Reconoce las columnas por sus cabeceras. `nil` si falta la fecha, el concepto o el importe.
    public static func columnasReconocidas(en cabecera: [String]) -> MapaDeColumnas? {
        let nombres = cabecera.map { Texto.plegado($0) }
        func primera(_ condicion: (String) -> Bool, excepto usadas: [Int?] = []) -> Int? {
            nombres.indices.first { indice in
                !usadas.contains(indice) && !nombres[indice].isEmpty && condicion(nombres[indice])
            }
        }
        func contiene(_ palabras: [String]) -> (String) -> Bool {
            { nombre in palabras.contains { nombre.contains($0) } }
        }

        // Si la única fecha es la fecha valor, esa es la fecha.
        var fechaValor = primera { $0.contains("valor") }
        let fecha: Int
        if let otra = primera({ $0.contains("fecha") || $0.hasPrefix("f.") || $0 == "dia" }, excepto: [fechaValor]) {
            fecha = otra
        } else if let laDeValor = fechaValor {
            fecha = laDeValor
            fechaValor = nil
        } else {
            return nil
        }

        var concepto: Int?
        for palabras in [["concepto"], ["descripcion"], ["detalle"], ["movimiento"], ["operacion"]] {
            concepto = primera(contiene(palabras), excepto: [fecha, fechaValor])
            if concepto != nil { break }
        }
        guard let concepto else { return nil }

        let usadas = [fecha, fechaValor, concepto]
        let saldo = primera(contiene(["saldo"]), excepto: usadas)
        // «Importe cargo» e «Importe abono» no son la columna del importe: son las otras dos.
        let deCargoOAbono = contiene(palabrasDeCargo + palabrasDeAbono)
        let importe = primera(
            { ($0.contains("importe") || $0 == "cantidad" || $0 == "euros") && !deCargoOAbono($0) },
            excepto: usadas + [saldo])
        let cargo = primera(contiene(palabrasDeCargo), excepto: usadas + [saldo, importe])
        let abono = primera(contiene(palabrasDeAbono), excepto: usadas + [saldo, importe, cargo])
        guard importe != nil || cargo != nil || abono != nil else { return nil }

        return MapaDeColumnas(
            fecha: fecha, fechaValor: fechaValor, concepto: concepto, importe: importe,
            cargo: importe == nil ? cargo : nil, abono: importe == nil ? abono : nil, saldo: saldo)
    }

    /// La columna que dice si cada importe es cargo o abono, cuando el importe va sin signo en
    /// una sola columna. Se reconoce por lo que contiene, no por su nombre: «Tipo» puede ser
    /// «D» y «H» o puede ser «Recibo» y «Transferencia».
    private static func columnaDeSentido(
        cabecera: [String], datos: ArraySlice<[String]>, columnas: MapaDeColumnas
    ) -> Int? {
        guard columnas.importe != nil else { return nil }
        let usadas = [columnas.fecha, columnas.fechaValor, columnas.concepto, columnas.importe, columnas.saldo]
        return cabecera.indices.first { indice in
            guard !usadas.contains(indice) else { return false }
            let valores = datos
                .filter { $0.indices.contains(columnas.fecha) && FechaBancaria.leer($0[columnas.fecha]) != nil }
                .compactMap { fila in fila.indices.contains(indice) ? Texto.plegado(fila[indice]) : nil }
                .filter { !$0.isEmpty }
            return !valores.isEmpty && valores.allSatisfy { cargos.contains($0) || abonos.contains($0) }
        }
    }

    // MARK: Filas

    /// El separador, contando solo lo que queda fuera de las comillas: un «;» dentro de un concepto
    /// entrecomillado no hace de un CSV con comas uno con puntos y comas. Cada línea empieza
    /// fuera de comillas, así una comilla suelta no descuadra las siguientes.
    private static func separadorDeCampos(_ muestra: Substring) -> Character {
        var puntoYComa = 0, tabuladores = 0
        var dentro = false
        for caracter in muestra {
            if caracter.isNewline {
                dentro = false
            } else if caracter == "\"" {
                dentro.toggle()
            } else if !dentro {
                if caracter == ";" { puntoYComa += 1 } else if caracter == "\t" { tabuladores += 1 }
            }
        }
        return puntoYComa > 0 ? ";" : tabuladores > 0 ? "\t" : ","
    }

    /// Las filas del CSV, con las comillas resueltas. El separador se deduce: ";" si aparece,
    /// si no el tabulador y, en último caso, la coma.
    ///
    /// Unas comillas solo encierran un campo si lo abren y lo cierran: al principio del campo y
    /// justo antes del separador o del final de la línea. Cualquier otra comilla es un carácter
    /// más (las pulgadas de «TV 55"»), para que una comilla suelta no se trague las filas siguientes.
    public static func filas(_ texto: String) -> [[String]] {
        var limpio = texto
        if limpio.hasPrefix("\u{FEFF}") { limpio.removeFirst() }
        let separador = separadorDeCampos(limpio.prefix(4000))
        let caracteres = Array(limpio)

        var filas: [[String]] = []
        var fila: [String] = []
        var campo = ""
        /// Posición de la comilla que abrió el campo en curso, si está entre comillas.
        var apertura: Int?
        /// Comillas que parecían abrir un campo y no lo cerraron: se leen como un carácter más.
        var sueltas = Set<Int>()
        var posicion = 0

        while posicion < caracteres.count {
            let caracter = caracteres[posicion]
            let siguiente = posicion + 1 < caracteres.count ? caracteres[posicion + 1] : nil
            posicion += 1

            if let abierta = apertura {
                if caracter.isNewline {
                    // El campo no se cerró en su línea: la comilla no abría nada. Se vuelve a ella.
                    sueltas.insert(abierta)
                    apertura = nil
                    campo = ""
                    posicion = abierta
                } else if caracter != "\"" {
                    campo.append(caracter)
                } else if siguiente == "\"" {
                    campo.append("\"")
                    posicion += 1
                } else if siguiente == nil || siguiente == separador || siguiente?.isNewline == true {
                    apertura = nil
                } else {
                    campo.append(caracter)
                }
            } else if caracter == "\"", !sueltas.contains(posicion - 1), campo.allSatisfy(\.isWhitespace) {
                apertura = posicion - 1
                campo = ""
            } else if caracter == separador {
                fila.append(campo)
                campo = ""
            } else if caracter.isNewline {
                fila.append(campo)
                filas.append(fila)
                fila = []
                campo = ""
            } else {
                campo.append(caracter)
            }

            // El archivo se acaba con un campo sin cerrar: igual que al acabarse la línea.
            if posicion == caracteres.count, let abierta = apertura {
                sueltas.insert(abierta)
                apertura = nil
                campo = ""
                posicion = abierta
            }
        }
        if !campo.isEmpty || !fila.isEmpty {
            fila.append(campo)
            filas.append(fila)
        }
        return filas.filter { $0.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }
}
