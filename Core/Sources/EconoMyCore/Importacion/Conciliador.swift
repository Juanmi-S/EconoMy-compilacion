import Foundation

/// Una línea del extracto que corresponde a un movimiento que ya estaba en la app
/// (un pago de Apple Pay, uno apuntado a mano o el gasto de un ticket).
public struct Emparejamiento: Equatable, Sendable {
    public let movimientoID: UUID
    public let linea: LineaExtracto
    /// Días entre el pago y la fecha del banco (el banco suele apuntarlo uno o dos días después).
    public let dias: Int

    public init(movimientoID: UUID, linea: LineaExtracto, dias: Int) {
        self.movimientoID = movimientoID
        self.linea = linea
        self.dias = dias
    }
}

/// Una línea que quizá sea un pago que ya estaba: mismo importe y fechas cercanas, pero el
/// nombre no se parece. No se decide sola: se pregunta al revisar la importación.
public struct PosibleRepetida: Equatable, Sendable, Identifiable {
    /// El pago que ya estaba y podría ser esta línea.
    public let movimientoID: UUID
    public let linea: LineaExtracto
    public let dias: Int
    /// El movimiento que se crea si no es el mismo pago.
    public let nuevo: Movimiento

    public init(movimientoID: UUID, linea: LineaExtracto, dias: Int, nuevo: Movimiento) {
        self.movimientoID = movimientoID
        self.linea = linea
        self.dias = dias
        self.nuevo = nuevo
    }

    public var id: UUID { nuevo.id }
}

/// Lo que se guarda al terminar de revisar una importación.
public struct ImportacionRevisada: Equatable, Sendable {
    /// Movimientos que se crean.
    public var crear: [Movimiento]
    /// Pagos que ya estaban y pasan a tener la línea del banco como respaldo.
    public var respaldar: [Emparejamiento]
    /// Traspasos entre cuentas propias que la app solo proponía y el usuario ha confirmado al
    /// revisar. Los que llevan la pista en el concepto se enlazan solos y no van aquí.
    public var traspasos: [ParDeTransferencia]

    public init(crear: [Movimiento], respaldar: [Emparejamiento], traspasos: [ParDeTransferencia] = []) {
        self.crear = crear
        self.respaldar = respaldar
        self.traspasos = traspasos
    }
}

/// Lo que hay que hacer al importar un extracto (PRD, CAP-4).
public struct Conciliacion: Equatable, Sendable {
    /// Movimientos que faltaban, listos para guardar: «por revisar», con origen importación.
    public var nuevos: [Movimiento]
    /// Pagos que ya estaban y corresponden a una línea: no se crean otra vez.
    public var emparejados: [Emparejamiento]
    /// Líneas que quizá sean un pago que ya estaba. Se crean salvo que el usuario diga que es el mismo.
    public var dudosas: [PosibleRepetida]
    /// Líneas importadas en una importación anterior (el mismo archivo otra vez).
    public var repetidas: Int

    public init(nuevos: [Movimiento], emparejados: [Emparejamiento], dudosas: [PosibleRepetida], repetidas: Int) {
        self.nuevos = nuevos
        self.emparejados = emparejados
        self.dudosas = dudosas
        self.repetidas = repetidas
    }

    /// Lo que se guarda. `mismas` son las dudosas (por su `id`) que el usuario reconoce como un
    /// pago que ya tenía; las demás se crean, porque crear de más se ve y se borra, y dar por
    /// repetida una línea que no lo era hace desaparecer dinero sin que nadie lo note.
    public func revisada(mismas: Set<UUID> = []) -> ImportacionRevisada {
        let reconocidas = dudosas.filter { mismas.contains($0.id) }
        let sinReconocer = dudosas.filter { !mismas.contains($0.id) }
        return ImportacionRevisada(
            crear: nuevos + sinReconocer.map(\.nuevo),
            respaldar: emparejados + reconocidas.map {
                Emparejamiento(movimientoID: $0.movimientoID, linea: $0.linea, dias: $0.dias)
            })
    }
}

extension LineaExtracto {
    /// Lo que se guarda de la línea en el movimiento que respalda.
    public var apunte: ApunteBancario {
        ApunteBancario(fecha: fecha, importe: importe, concepto: concepto)
    }
}

/// Cruza las líneas de un extracto con los movimientos que ya hay en la cuenta para crear
/// solo los que faltan (TRD: mismo importe, fecha cercana y comercio parecido).
///
/// 1. Una línea con el mismo día, importe y concepto que la que respalda a un movimiento de
///    la cuenta ya se importó: se cuenta como repetida.
/// 2. Si no, se busca un pago sin respaldo del banco (Apple Pay, a mano, ticket...) del mismo
///    importe y con 3 días o menos de diferencia. Si el comercio se parece, se empareja. Si no
///    se parece, es una posible repetida y decide el usuario. Una aportación a la cuenta
///    compartida apuntada a mano se empareja siempre.
/// 3. El resto son nuevos, con la categoría que pongan las reglas.
///
/// Un movimiento que ya tiene su línea del banco (porque salió de un extracto o porque se
/// emparejó con una) no sirve para ninguna otra: dos recibos del mismo importe en extractos
/// seguidos son dos. Y cada movimiento sirve para una sola línea, así que dos cafés iguales
/// el mismo día siguen siendo dos.
public enum Conciliador {

    public static func conciliar(
        _ lineas: [LineaExtracto],
        cuentaID: UUID,
        existentes: [Movimiento],
        reglas: [Regla] = [],
        margenDias: Int = 3,
        calendario: Calendar = .madrid
    ) -> Conciliacion {
        // Lo que el banco ya ha contado, por día y concepto, y los pagos que aún no tienen línea.
        struct Clave: Hashable {
            let dia: Date
            let concepto: String
        }
        func clave(_ apunte: ApunteBancario) -> Clave {
            Clave(dia: calendario.startOfDay(for: apunte.fecha), concepto: Texto.plegado(apunte.concepto))
        }
        struct Pago {
            let movimiento: Movimiento
            let orden: Int
            /// El día del pago como número, para restar días sin preguntar al calendario cada vez.
            let dia: Int
            let palabrasDelComercio: Set<String>
            let palabrasDelConcepto: Set<String>
        }
        // Con 5000 líneas y 5000 pagos del mismo importe hay cientos de miles de parejas que
        // mirar: el día de cada fecha y las palabras de cada nombre se calculan una sola vez.
        func numeroDeDia(_ fecha: Date) -> Int { FechaBancaria.numeroDeDia(fecha, calendario: calendario) }
        var palabrasGuardadas: [String: Set<String>] = [:]
        func palabras(_ texto: String) -> Set<String> {
            if let guardadas = palabrasGuardadas[texto] { return guardadas }
            let nuevas = Comercios.palabras(texto)
            palabrasGuardadas[texto] = nuevas
            return nuevas
        }
        var importadas: [Clave: [(importe: Decimal, id: UUID, orden: Int)]] = [:]
        var sinRespaldo: [Double: [Pago]] = [:]
        var orden = 0
        for movimiento in existentes where movimiento.cuentaID == cuentaID {
            if let apunte = movimiento.respaldoBancario {
                importadas[clave(apunte), default: []].append((apunte.importe, movimiento.id, orden))
                orden += 1
            } else {
                sinRespaldo[casilla(movimiento.importe), default: []].append(Pago(
                    movimiento: movimiento, orden: orden, dia: numeroDeDia(movimiento.fecha),
                    palabrasDelComercio: palabras(movimiento.comercio),
                    palabrasDelConcepto: palabras(movimiento.conceptoOriginal)))
                orden += 1
            }
        }

        // 1. Ya importadas.
        var pendientes: [Int] = []
        var repetidas = 0
        for (indice, linea) in lineas.enumerated() {
            let suClave = clave(linea.apunte)
            if let posicion = importadas[suClave]?.firstIndex(where: { $0.importe == linea.importe }) {
                importadas[suClave]?.remove(at: posicion)
                repetidas += 1
            } else {
                pendientes.append(indice)
            }
        }

        // 2. Pagos que ya estaban.
        struct Candidato {
            let linea: Int
            let movimiento: UUID
            let orden: Int
            let parecido: Double
            let dias: Int
        }
        var candidatos: [Candidato] = []
        for indice in pendientes {
            let linea = lineas[indice]
            guard let pagos = sinRespaldo[casilla(linea.importe)] else { continue }
            let diaDeLaLinea = numeroDeDia(linea.fecha)
            let palabrasDeLaLinea = palabras(linea.concepto)
            for pago in pagos {
                let dias = abs(pago.dia - diaDeLaLinea)
                guard dias <= margenDias, pago.movimiento.importe == linea.importe else { continue }
                // Una aportación apuntada a mano en la cuenta compartida nunca se parece al
                // concepto del banco («Tu aportación» y «TRANSFERENCIA DE...»), y es la misma.
                let parecido = pago.movimiento.aportante != nil ? 1 : max(
                    Comercios.parecido(palabrasDeLaLinea, pago.palabrasDelComercio),
                    Comercios.parecido(palabrasDeLaLinea, pago.palabrasDelConcepto))
                candidatos.append(Candidato(
                    linea: indice, movimiento: pago.movimiento.id, orden: pago.orden, parecido: parecido, dias: dias))
            }
        }

        var lineasUsadas = Set<Int>()
        var movimientosUsados = Set<UUID>()
        func libre(_ candidato: Candidato) -> Bool {
            !lineasUsadas.contains(candidato.linea) && !movimientosUsados.contains(candidato.movimiento)
        }
        func usar(_ candidato: Candidato) {
            lineasUsadas.insert(candidato.linea)
            movimientosUsados.insert(candidato.movimiento)
        }

        // Los que se parecen, del más parecido y cercano al menos.
        var seguros: [Candidato] = []
        let parecidos = candidatos
            .filter { $0.parecido >= 0.5 }
            .sorted { a, b in
                if a.parecido != b.parecido { return a.parecido > b.parecido }
                return (a.dias, a.linea, a.orden) < (b.dias, b.linea, b.orden)
            }
        for candidato in parecidos where libre(candidato) {
            usar(candidato)
            seguros.append(candidato)
        }

        // Los que solo coinciden en importe y fechas: el nombre del banco y el de Cartera a veces
        // no se parecen en nada, pero también puede ser otro pago distinto. Se preguntan.
        var dudosos: [Candidato] = []
        let soloImporte = candidatos
            .filter(libre)
            .sorted { a, b in (a.dias, a.linea, a.orden) < (b.dias, b.linea, b.orden) }
        for candidato in soloImporte where libre(candidato) {
            usar(candidato)
            dudosos.append(candidato)
        }

        // Lo importado que ninguna línea de esta importación ha reconocido, por importe y día. Una
        // línea con el mismo importe y el mismo día pero otro texto (otro formato del mismo banco:
        // un CSV y una Norma 43 no describen igual la misma compra) quizá sea esa misma compra: ni
        // se crea sin preguntar ni se da por repetida, se pregunta. Lo mismo si los separan uno o
        // dos días (fecha de operación frente a fecha valor) y el día de lo importado cae dentro
        // del tramo que abarca el extracto: si el extracto abarca ese día y no trae esa compra con
        // su texto, es que la describe de otra forma o con otra fecha. Fuera del tramo no se
        // pregunta, para que una compra habitual del mismo importe (el billete de todos los días)
        // no genere preguntas con cada extracto. Cada compra importada sirve para una sola línea.
        // Sale de lo que ha quedado en `importadas` tras el paso 1, sin volver a recorrer todo lo
        // guardado; el orden es el de `existentes`, para que el resultado no dependa del
        // diccionario. La casilla solo agrupa: el importe se compara después, exacto.
        struct CasillaDeDia: Hashable {
            let importe: Double
            let dia: Int
        }
        var sinReconocer: [CasillaDeDia: [(importe: Decimal, id: UUID, orden: Int)]] = [:]
        var primerDia = Int.max
        var ultimoDia = Int.min
        if pendientes.contains(where: { !lineasUsadas.contains($0) }) {
            for linea in lineas {
                let dia = numeroDeDia(linea.fecha)
                primerDia = min(primerDia, dia)
                ultimoDia = max(ultimoDia, dia)
            }
            for (suClave, resto) in importadas {
                let dia = numeroDeDia(suClave.dia)
                for importado in resto {
                    sinReconocer[CasillaDeDia(importe: casilla(importado.importe), dia: dia), default: []].append(
                        (importado.importe, importado.id, importado.orden))
                }
            }
            for grupo in sinReconocer.keys {
                sinReconocer[grupo]?.sort { $0.orden < $1.orden }
            }
        }
        /// El primer importado libre de ese importe y día, si lo hay.
        func libreDeOtroTexto(_ importe: Decimal, dia: Int) -> (id: UUID, orden: Int)? {
            guard let grupo = sinReconocer[CasillaDeDia(importe: casilla(importe), dia: dia)],
                  let elegido = grupo.first(where: { $0.importe == importe && !movimientosUsados.contains($0.id) })
            else { return nil }
            return (elegido.id, elegido.orden)
        }
        var dudosasDeOtroTexto: [Candidato] = []
        // Por distancia, y en cada una todas las líneas: primero cada línea con lo de su mismo
        // día, después a un día y después a dos. Línea a línea, la del día 16 se quedaría con la
        // compra importada del 15 y la línea del 15, que es la suya, se crearía duplicada. A
        // igual distancia, lo de menor orden.
        for distancia in 0...2 {
            for indice in pendientes where !lineasUsadas.contains(indice) {
                let linea = lineas[indice]
                let dia = numeroDeDia(linea.fecha)
                let dias = distancia == 0 ? [dia] : [dia - distancia, dia + distancia]
                var elegido: (id: UUID, orden: Int)?
                for diaImportado in dias where distancia == 0 || (diaImportado >= primerDia && diaImportado <= ultimoDia) {
                    guard let posible = libreDeOtroTexto(linea.importe, dia: diaImportado) else { continue }
                    if let actual = elegido, actual.orden <= posible.orden { continue }
                    elegido = posible
                }
                guard let elegido else { continue }
                movimientosUsados.insert(elegido.id)
                lineasUsadas.insert(indice)
                dudosasDeOtroTexto.append(Candidato(
                    linea: indice, movimiento: elegido.id, orden: elegido.orden, parecido: 0, dias: distancia))
            }
        }
        dudosos.append(contentsOf: dudosasDeOtroTexto)

        // 3. Nuevos.
        let nuevos = pendientes
            .filter { !lineasUsadas.contains($0) }
            .map { movimiento(desde: lineas[$0], cuentaID: cuentaID, reglas: reglas) }
        let emparejados = seguros
            .sorted { $0.linea < $1.linea }
            .map { Emparejamiento(movimientoID: $0.movimiento, linea: lineas[$0.linea], dias: $0.dias) }
        let dudosas = dudosos
            .sorted { $0.linea < $1.linea }
            .map { candidato in
                PosibleRepetida(
                    movimientoID: candidato.movimiento, linea: lineas[candidato.linea], dias: candidato.dias,
                    nuevo: movimiento(desde: lineas[candidato.linea], cuentaID: cuentaID, reglas: reglas))
            }
        return Conciliacion(nuevos: nuevos, emparejados: emparejados, dudosas: dudosas, repetidas: repetidas)
    }

    /// El movimiento que se crea para una línea nueva del extracto.
    public static func movimiento(desde linea: LineaExtracto, cuentaID: UUID, reglas: [Regla] = []) -> Movimiento {
        let comercio = NormalizadorDeComercios.limpiar(linea.concepto)
        let regla = MotorDeReglas.regla(para: comercio, en: reglas)
        return Movimiento(
            fecha: linea.fecha,
            importe: linea.importe,
            conceptoOriginal: linea.concepto,
            comercio: comercio,
            origen: .importacion,
            estado: .porRevisar,
            cuentaID: cuentaID,
            categoriaID: regla?.categoriaID,
            origenCategoria: regla == nil ? nil : .regla,
            banco: linea.apunte)
    }

    /// Casilla en la que buscar los pagos de un importe. Solo agrupa: la igualdad se comprueba
    /// después con el importe exacto.
    private static func casilla(_ importe: Decimal) -> Double {
        NSDecimalNumber(decimal: importe).doubleValue
    }
}

/// Parecido entre dos nombres de comercio, de 0 a 1.
enum Comercios {

    /// Palabras que salen en los conceptos del banco y no dicen nada del comercio.
    private static let vacias: Set<String> = [
        "compra", "compras", "pago", "pagos", "tarj", "tarjeta", "con", "por", "para", "recibo", "adeudo",
        "cargo", "abono", "transf", "transferencia", "traspaso", "bizum", "online", "www", "com", "comercio",
        "del", "las", "los", "fecha", "ref", "num", "nº", "contactless",
    ]

    static func palabras(_ texto: String) -> Set<String> {
        let limpio = Texto.plegado(NormalizadorDeComercios.limpiar(texto))
        return Set(limpio.split(separator: " ").map(String.init).filter { palabra in
            palabra.count >= 3 && !vacias.contains(palabra) && !palabra.allSatisfy(\.isNumber)
        })
    }

    /// Palabras en común entre las del nombre más corto: "Mercadona" y "COMPRA TARJ. 1234
    /// MERCADONA VALENCIA" se parecen 1.
    static func parecido(_ a: String, _ b: String) -> Double {
        parecido(palabras(a), palabras(b))
    }

    static func parecido(_ x: Set<String>, _ y: Set<String>) -> Double {
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        return Double(x.intersection(y).count) / Double(min(x.count, y.count))
    }
}
