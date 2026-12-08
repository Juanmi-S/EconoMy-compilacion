import Foundation

/// Una transferencia entre dos cuentas propias: la salida de una y la entrada en la otra.
public struct ParDeTransferencia: Hashable, Sendable {
    public let salida: UUID
    public let entrada: UUID

    public init(salida: UUID, entrada: UUID) {
        self.salida = salida
        self.entrada = entrada
    }
}

/// Lo que encuentra el buscador de traspasos entre cuentas propias.
public struct TraspasosEncontrados: Equatable, Sendable {
    /// Alguno de los dos lados habla de una cuenta propia («traspaso», «entre cuentas», el IBAN de
    /// la otra cuenta, o su nombre en un concepto que dice «transferencia»): se enlazan solos.
    public var seguros: [ParDeTransferencia]
    /// Solo coinciden el importe y las fechas: se proponen y decide el usuario.
    public var sugeridos: [ParDeTransferencia]

    public init(seguros: [ParDeTransferencia] = [], sugeridos: [ParDeTransferencia] = []) {
        self.seguros = seguros
        self.sugeridos = sugeridos
    }
}

/// Busca las transferencias entre cuentas propias para que no cuenten como gasto ni como
/// ingreso (PRD, CAP-6): una salida y una entrada del mismo importe en dos cuentas propias
/// distintas, con 3 días o menos de diferencia.
///
/// Que coincidan el importe y las fechas no basta para enlazarlas solas: un Bizum enviado
/// desde una cuenta y otro recibido en otra, de 50 € los dos, no son un traspaso. Se enlazan
/// solas cuando el concepto de alguno de los dos lados habla de una cuenta propia (traspaso, entre
/// cuentas, el IBAN de la otra, o su nombre junto a la palabra «transferencia» en el mismo concepto);
/// con una «transferencia» a secas, que también es lo que se paga y se cobra a terceros, o con un
/// nombre de cuenta a secas («Tarjeta» sale en cualquier devolución de compra), es una sugerencia.
///
/// Nunca empareja ni propone:
/// - movimientos de cuentas compartidas (lo que aportas a la cuenta con tu pareja es gasto tuyo),
/// - aportaciones,
/// - compras (Apple Pay, tickets),
/// - movimientos a los que el usuario ya puso categoría a mano,
/// - los que ya forman parte de una transferencia,
/// - una pareja de la que el usuario dijo «No es un traspaso».
public enum Transferencias {

    public static func buscar(
        _ movimientos: [Movimiento], cuentas: [Cuenta], margenDias: Int = 3, calendario: Calendar = .madrid
    ) -> TraspasosEncontrados {
        buscar(movimientos, cuentas: cuentas, margenDias: margenDias, calendario: calendario, conAlgunoDe: nil)
    }

    /// Con `conAlgunoDe`, solo cuentan las parejas en las que interviene alguno de esos
    /// movimientos: las demás ni se devuelven ni le quitan la pareja a otra.
    private static func buscar(
        _ movimientos: [Movimiento], cuentas: [Cuenta], margenDias: Int, calendario: Calendar,
        conAlgunoDe obligados: Set<UUID>?
    ) -> TraspasosEncontrados {
        let propias = Set(cuentas.filter { !$0.compartida }.map(\.id))
        let posibles = movimientos.filter { movimiento in
            guard let cuenta = movimiento.cuentaID, propias.contains(cuenta) else { return false }
            return !movimiento.esTransferencia
                && movimiento.aportante == nil
                && movimiento.origen != .applePay && movimiento.origen != .ticket
                && movimiento.origenCategoria != .usuario
                && movimiento.importe != 0
        }

        // Las entradas, agrupadas por importe para no comparar cada salida con todas.
        var entradas: [Double: [Movimiento]] = [:]
        var salidas: [Movimiento] = []
        for movimiento in posibles {
            if movimiento.importe < 0 {
                salidas.append(movimiento)
            } else {
                let casilla = NSDecimalNumber(decimal: movimiento.importe).doubleValue
                entradas[casilla, default: []].append(movimiento)
            }
        }

        let cuentaDe = Dictionary(cuentas.map { ($0.id, $0) }, uniquingKeysWith: { primera, _ in primera })
        struct Candidato {
            let salida: Movimiento
            let entrada: Movimiento
            let dias: Int
            let pista: Bool
            let ordenSalida: Int
            let ordenEntrada: Int
        }
        var candidatos: [Candidato] = []
        for (ordenSalida, salida) in salidas.enumerated() {
            let casilla = NSDecimalNumber(decimal: -salida.importe).doubleValue
            guard let delImporte = entradas[casilla] else { continue }
            for (ordenEntrada, entrada) in delImporte.enumerated()
            where entrada.importe == -salida.importe && entrada.cuentaID != salida.cuentaID {
                guard salida.traspasoDescartado != entrada.id, entrada.traspasoDescartado != salida.id else { continue }
                if let obligados, !obligados.contains(salida.id), !obligados.contains(entrada.id) { continue }
                let dias = FechaBancaria.dias(entre: salida.fecha, y: entrada.fecha, calendario: calendario)
                guard dias <= margenDias else { continue }
                candidatos.append(Candidato(
                    salida: salida, entrada: entrada, dias: dias,
                    pista: esDeCuentaPropia(salida, hacia: cuentaDe[entrada.cuentaID ?? UUID()])
                        || esDeCuentaPropia(entrada, hacia: cuentaDe[salida.cuentaID ?? UUID()]),
                    ordenSalida: ordenSalida, ordenEntrada: ordenEntrada))
            }
        }

        // Los más cercanos en el tiempo primero. Los que hablan de una cuenta propia eligen antes
        // que los que solo coinciden en importe.
        candidatos.sort { a, b in
            (a.dias, a.salida.fecha, a.ordenSalida, a.ordenEntrada) < (b.dias, b.salida.fecha, b.ordenSalida, b.ordenEntrada)
        }
        var usados = Set<UUID>()
        func elegir(conPista: Bool) -> [ParDeTransferencia] {
            var pares: [ParDeTransferencia] = []
            for candidato in candidatos
            where candidato.pista == conPista
                && !usados.contains(candidato.salida.id) && !usados.contains(candidato.entrada.id) {
                usados.insert(candidato.salida.id)
                usados.insert(candidato.entrada.id)
                pares.append(ParDeTransferencia(salida: candidato.salida.id, entrada: candidato.entrada.id))
            }
            return pares
        }
        let seguros = elegir(conPista: true)
        let sugeridos = elegir(conPista: false)
        return TraspasosEncontrados(seguros: seguros, sugeridos: sugeridos)
    }

    /// Los traspasos que se enlazan solos: los que tienen la pista en algún lado.
    public static func emparejar(
        _ movimientos: [Movimiento], cuentas: [Cuenta], margenDias: Int = 3, calendario: Calendar = .madrid
    ) -> [ParDeTransferencia] {
        buscar(movimientos, cuentas: cuentas, margenDias: margenDias, calendario: calendario).seguros
    }

    /// Al importar: los traspasos en los que interviene alguna transacción nueva. Los de dos
    /// transacciones que ya estaban no se tocan ni se vuelven a proponer con cada extracto, y
    /// tampoco le quitan la pareja a una nueva.
    public static func alImportar(
        nuevos: [Movimiento], existentes: [Movimiento], cuentas: [Cuenta], margenDias: Int = 3,
        calendario: Calendar = .madrid
    ) -> TraspasosEncontrados {
        buscar(
            existentes + nuevos, cuentas: cuentas, margenDias: margenDias, calendario: calendario,
            conAlgunoDe: Set(nuevos.map(\.id)))
    }

    /// «No es un traspaso»: desenlaza la pareja si estaba enlazada y la recuerda, para no
    /// volver a enlazarla ni a proponerla. Los dos movimientos vuelven a contar como gasto e ingreso.
    public static func descartar(_ par: ParDeTransferencia, en movimientos: [Movimiento]) -> [Movimiento] {
        movimientos.map { movimiento in
            let otro: UUID
            if movimiento.id == par.salida {
                otro = par.entrada
            } else if movimiento.id == par.entrada {
                otro = par.salida
            } else {
                return movimiento
            }
            var suelto = movimiento
            if suelto.transferenciaPar == otro { suelto.transferenciaPar = nil }
            suelto.traspasoDescartado = otro
            return suelto
        }
    }

    // MARK: Traspaso apuntado a mano

    /// Por qué no se puede apuntar un traspaso.
    public enum ProblemaDeTraspaso: Error, Equatable, Sendable {
        case importe
        case mismaCuenta
        /// Lo que pasas a la cuenta compartida es una aportación (un gasto tuyo), no un traspaso.
        case cuentaCompartida

        public var texto: String {
            switch self {
            case .importe: "Escribe un importe mayor que cero."
            case .mismaCuenta: "Elige dos cuentas distintas."
            case .cuentaCompartida:
                "Lo que pasas a una cuenta compartida es una aportación, no un traspaso: apúntalo como gasto en tu cuenta."
            }
        }
    }

    /// Comprueba que un traspaso se puede apuntar. `nil` si todo está bien.
    public static func problema(importe: Decimal, origen: Cuenta, destino: Cuenta) -> ProblemaDeTraspaso? {
        if Dinero.redondear(importe) <= 0 || Dinero.redondear(importe) > Cotas.importeMaximo { return .importe }
        if origen.id == destino.id { return .mismaCuenta }
        if origen.compartida || destino.compartida { return .cuentaCompartida }
        return nil
    }

    /// Un traspaso apuntado a mano entre dos cuentas propias: la salida de una y la entrada en
    /// la otra, el mismo día y por el mismo importe, ya enlazadas. No cuenta como gasto ni
    /// como ingreso, y mueve los dos saldos.
    public static func manual(
        importe: Decimal, fecha: Date, origen: Cuenta, destino: Cuenta, nota: String = ""
    ) throws -> (salida: Movimiento, entrada: Movimiento) {
        if let problema = problema(importe: importe, origen: origen, destino: destino) { throw problema }
        let cantidad = Dinero.redondear(importe)
        let idSalida = UUID()
        let idEntrada = UUID()
        let salida = Movimiento(
            id: idSalida, fecha: fecha, importe: -cantidad, comercio: tituloDeSalida(hacia: destino), nota: nota,
            origen: .manual, estado: .confirmado, cuentaID: origen.id,
            transferenciaPar: idEntrada, traspasoManual: true)
        let entrada = Movimiento(
            id: idEntrada, fecha: fecha, importe: cantidad, comercio: tituloDeEntrada(desde: origen), nota: nota,
            origen: .manual, estado: .confirmado, cuentaID: destino.id,
            transferenciaPar: idSalida, traspasoManual: true)
        return (salida, entrada)
    }

    /// Cambia un traspaso apuntado a mano: los dos lados siguen iguales en importe, fecha y nota.
    public static func cambiar(
        salida: Movimiento, entrada: Movimiento,
        importe: Decimal, fecha: Date, origen: Cuenta, destino: Cuenta, nota: String
    ) throws -> (salida: Movimiento, entrada: Movimiento) {
        if let problema = problema(importe: importe, origen: origen, destino: destino) { throw problema }
        let cantidad = Dinero.redondear(importe)
        var nuevaSalida = salida
        nuevaSalida.importe = -cantidad
        nuevaSalida.fecha = fecha
        nuevaSalida.cuentaID = origen.id
        nuevaSalida.comercio = tituloDeSalida(hacia: destino)
        nuevaSalida.nota = nota
        nuevaSalida.categoriaID = nil
        nuevaSalida.origenCategoria = nil
        nuevaSalida.estado = .confirmado
        var nuevaEntrada = entrada
        nuevaEntrada.importe = cantidad
        nuevaEntrada.fecha = fecha
        nuevaEntrada.cuentaID = destino.id
        nuevaEntrada.comercio = tituloDeEntrada(desde: origen)
        nuevaEntrada.nota = nota
        nuevaEntrada.categoriaID = nil
        nuevaEntrada.origenCategoria = nil
        nuevaEntrada.estado = .confirmado
        return (nuevaSalida, nuevaEntrada)
    }

    public static func tituloDeSalida(hacia destino: Cuenta) -> String {
        "Traspaso a \(destino.nombre)"
    }

    public static func tituloDeEntrada(desde origen: Cuenta) -> String {
        "Traspaso desde \(origen.nombre)"
    }

    /// Los movimientos con cada par enlazado al otro.
    public static func aplicar(_ pares: [ParDeTransferencia], a movimientos: [Movimiento]) -> [Movimiento] {
        var pareja: [UUID: UUID] = [:]
        for par in pares {
            pareja[par.salida] = par.entrada
            pareja[par.entrada] = par.salida
        }
        return movimientos.map { movimiento in
            guard let otro = pareja[movimiento.id] else { return movimiento }
            var enlazado = movimiento
            enlazado.transferenciaPar = otro
            return enlazado
        }
    }

    /// El concepto habla de una cuenta propia: dice «traspaso» o «entre cuentas», trae el IBAN de
    /// la otra cuenta, o nombra la otra cuenta Y dice «transferencia» en el mismo concepto. Ni una
    /// «transferencia» a secas (casi todo lo que entra o sale por banco lo dice, también lo que se
    /// paga a terceros) ni un nombre de cuenta a secas («Tarjeta», «Ahorro»: salen en cualquier
    /// concepto) bastan.
    private static func esDeCuentaPropia(_ movimiento: Movimiento, hacia otra: Cuenta?) -> Bool {
        let texto = Texto.plegado(movimiento.conceptoOriginal + " " + movimiento.comercio)
        if ["traspaso", "trasp.", "entre cuentas", "cuenta propia", "cuentas propias", "mi cuenta"].contains(where: texto.contains) {
            return true
        }
        guard let otra else { return false }
        let palabras = " " + texto.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ") + " "
        let nombre = Texto.plegado(otra.nombre).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
        if nombre.count >= 3, pareceTransferencia(texto), palabras.contains(" " + nombre + " ") { return true }
        // Los dos van plegados (sin mayúsculas ni tildes) y sin espacios ni signos.
        let iban = Texto.plegado(otra.iban).filter { $0.isLetter || $0.isNumber }
        return iban.count >= 8 && texto.filter { $0.isLetter || $0.isNumber }.contains(iban)
    }

    /// El texto (ya plegado) dice «transferencia» (o «transf.»). Sola no prueba que sea entre
    /// cuentas propias: solo vale junto al nombre de la otra cuenta en el mismo concepto.
    private static func pareceTransferencia(_ texto: String) -> Bool {
        texto.contains("transf")
    }
}
