import Foundation

/// Lo que tienes de un activo y lo que vale.
public struct Posicion: Identifiable, Equatable, Sendable {
    public let activo: Activo
    public let cantidad: Decimal
    /// Lo que costó lo que queda, con comisiones (método del precio medio).
    public let coste: Decimal
    /// El último precio conocido: uno apuntado a mano o el de la última compra o venta.
    public let precio: Decimal?
    public let fechaPrecio: Date?

    public var id: UUID { activo.id }

    /// Cantidad × último precio. Sin precio, lo que costó.
    public var valor: Decimal { precio.map { Dinero.redondear(cantidad * $0) } ?? coste }
    public var ganancia: Decimal { valor - coste }

    /// Coste / cantidad, con los decimales de un precio (`Dinero.decimalesDePrecio`).
    public var precioMedio: Decimal? {
        guard cantidad > 0 else { return nil }
        return Dinero.redondearPrecio(coste / cantidad)
    }
}

/// Una venta que no cuadra: vende más participaciones de las que había en ese momento.
public struct VentaDescubierta: Equatable, Sendable {
    public let venta: Operacion
    /// Las participaciones que había justo antes de esa venta.
    public let disponibles: Decimal
}

/// Cuánto pesa un tipo de activo en la cartera y cuánto debería pesar.
public struct RepartoPorTipo: Identifiable, Equatable, Sendable {
    public let tipo: TipoActivo
    public let valor: Decimal
    /// Del valor total (0,6 = 60 %), con 4 decimales.
    public let fraccion: Decimal
    /// El peso que se quiere, si se ha fijado.
    public let objetivo: Decimal?

    public var id: TipoActivo { tipo }
    /// Positivo si pesa más de lo que se quiere.
    public var desvio: Decimal? { objetivo.map { fraccion - $0 } }
}

/// La cartera de un vistazo (PRD, INV-3).
public struct ResumenCartera: Equatable, Sendable {
    /// Las posiciones abiertas, de más a menos valor.
    public let posiciones: [Posicion]
    public let valor: Decimal
    /// Lo puesto en compras menos lo recuperado en ventas, con comisiones.
    public let aportado: Decimal
    /// Dividendos cobrados (netos de retención) menos comisiones sueltas.
    public let rendimientos: Decimal
    /// TIR anual (0,075 = 7,5 %). `nil` con menos de 30 días de historia o sin flujos.
    public let tir: Double?
    public let reparto: [RepartoPorTipo]
    /// El precio más antiguo de los que valoran la cartera: si es viejo, hay que actualizarlo.
    public let precioMasAntiguo: Date?

    /// Valor − aportado + rendimientos.
    public var ganancia: Decimal { valor - aportado + rendimientos }
}

public enum Cartera {

    /// Las posiciones a una fecha, solo con operaciones confirmadas. Incluye las cerradas
    /// (cantidad 0) para poder ver su historia.
    public static func posiciones(_ datos: DatosCartera, al fecha: Date) -> [Posicion] {
        let operaciones = confirmadas(datos.operaciones, hasta: fecha).sorted(by: vaAntes)
        var cantidad: [UUID: Decimal] = [:]
        var coste: [UUID: Decimal] = [:]
        var ultimaOperacion: [UUID: Operacion] = [:]

        for operacion in operaciones {
            let id = operacion.activoID
            switch operacion.tipo {
            case .compra:
                cantidad[id, default: 0] += operacion.cantidad
                coste[id, default: 0] += operacion.bruto + operacion.gastos
                ultimaOperacion[id] = operacion
            case .venta:
                let tenia = cantidad[id, default: 0]
                if tenia > 0 {
                    let vendida = min(operacion.cantidad, tenia)
                    coste[id, default: 0] -= Dinero.redondear(coste[id, default: 0] * vendida / tenia)
                }
                cantidad[id, default: 0] -= operacion.cantidad
                if cantidad[id, default: 0] <= 0 {
                    cantidad[id] = 0
                    coste[id] = 0
                }
                ultimaOperacion[id] = operacion
            case .dividendo, .comision:
                break
            }
        }

        return datos.activos.map { activo in
            let apuntado = datos.precios
                .filter { $0.activoID == activo.id && $0.fecha <= fecha }
                .max { $0.fecha < $1.fecha }
            let ultimo = ultimoPrecio(apuntado: apuntado, operacion: ultimaOperacion[activo.id])
            return Posicion(
                activo: activo, cantidad: cantidad[activo.id] ?? 0, coste: coste[activo.id] ?? 0,
                precio: ultimo?.valor, fechaPrecio: ultimo?.fecha)
        }
    }

    /// Valor, aportado, ganancia, TIR y reparto de la cartera (o de las posiciones de una cuenta).
    public static func resumen(
        _ datos: DatosCartera,
        objetivo: [TipoActivo: Decimal] = [:],
        cuentaID: UUID? = nil,
        al fecha: Date
    ) -> ResumenCartera {
        let activos = cuentaID.map { id in datos.activos.filter { $0.cuentaID == id } } ?? datos.activos
        let ids = Set(activos.map(\.id))
        let filtrados = DatosCartera(
            activos: activos,
            operaciones: datos.operaciones.filter { ids.contains($0.activoID) },
            precios: datos.precios.filter { ids.contains($0.activoID) })

        let abiertas = posiciones(filtrados, al: fecha)
            .filter { $0.cantidad > 0 }
            .sorted { $0.valor > $1.valor }
        let valor = abiertas.reduce(Decimal(0)) { $0 + $1.valor }

        let operaciones = confirmadas(filtrados.operaciones, hasta: fecha)
        let aportado = operaciones
            .filter { $0.tipo == .compra || $0.tipo == .venta }
            .reduce(Decimal(0)) { $0 - $1.flujo }
        let rendimientos = operaciones
            .filter { $0.tipo == .dividendo || $0.tipo == .comision }
            .reduce(Decimal(0)) { $0 + $1.flujo }

        var flujos = operaciones.map { (fecha: $0.fecha, importe: $0.flujo) }
        if valor > 0 { flujos.append((fecha: fecha, importe: valor)) }

        let porTipo = Dictionary(grouping: abiertas, by: \.activo.tipo)
        let reparto = TipoActivo.allCases.compactMap { tipo -> RepartoPorTipo? in
            let valorTipo = (porTipo[tipo] ?? []).reduce(Decimal(0)) { $0 + $1.valor }
            guard valorTipo > 0 || objetivo[tipo] != nil else { return nil }
            let fraccion = valor > 0 ? redondear(valorTipo / valor, decimales: 4) : 0
            return RepartoPorTipo(tipo: tipo, valor: valorTipo, fraccion: fraccion, objetivo: objetivo[tipo])
        }
        .sorted { $0.valor > $1.valor }

        return ResumenCartera(
            posiciones: abiertas, valor: valor, aportado: aportado, rendimientos: rendimientos,
            tir: tir(flujos), reparto: reparto,
            precioMasAntiguo: abiertas.compactMap(\.fechaPrecio).min())
    }

    /// TIR anual (XIRR) de unos flujos fechados: negativo lo que se mete, positivo lo que se saca
    /// (y el valor actual como último flujo). `nil` si no hay de los dos signos o abarcan menos
    /// de 30 días, porque anualizar unos pocos días da cifras sin sentido.
    public static func tir(_ flujos: [(fecha: Date, importe: Decimal)]) -> Double? {
        let validos = flujos.filter { $0.importe != 0 }
        guard validos.contains(where: { $0.importe < 0 }), validos.contains(where: { $0.importe > 0 }),
              let inicio = validos.map(\.fecha).min(), let fin = validos.map(\.fecha).max(),
              fin.timeIntervalSince(inicio) >= 30 * 86_400
        else { return nil }

        let puntos = validos.map { flujo in
            (años: flujo.fecha.timeIntervalSince(inicio) / (365 * 86_400),
             importe: NSDecimalNumber(decimal: flujo.importe).doubleValue)
        }
        func valorActual(_ tasa: Double) -> Double {
            puntos.reduce(0) { $0 + $1.importe / pow(1 + tasa, $1.años) }
        }

        // Bisección: robusta aunque los flujos cambien de signo varias veces.
        var bajo = -0.9999
        var alto = 10.0
        var enBajo = valorActual(bajo)
        guard enBajo.sign != valorActual(alto).sign else { return nil }
        for _ in 0..<200 {
            let medio = (bajo + alto) / 2
            let enMedio = valorActual(medio)
            if abs(enMedio) < 1e-9 || alto - bajo < 1e-10 { return medio }
            if enMedio.sign == enBajo.sign {
                bajo = medio
                enBajo = enMedio
            } else {
                alto = medio
            }
        }
        return (bajo + alto) / 2
    }

    /// Lo que las operaciones confirmadas han movido el efectivo de una cuenta, con la misma
    /// regla que los movimientos (`Saldos`): el saldo inicial ya incluye lo de antes de su
    /// instante, y lo de después lo mueve aunque sea el mismo día.
    public static func efectoEnCaja(
        de cuenta: Cuenta, datos: DatosCartera, al fecha: Date, calendario: Calendar = .madrid
    ) -> Decimal {
        let ids = Set(datos.activos.filter { $0.cuentaID == cuenta.id }.map(\.id))
        let propias = datos.operaciones.filter { ids.contains($0.activoID) && $0.estado == .confirmada }
        let diaInicial = calendario.startOfDay(for: cuenta.fechaSaldoInicial)
        let diaFecha = calendario.startOfDay(for: fecha)
        func incluida(_ operacion: Operacion) -> Bool {
            Saldos.yaIncluido(operacion.fecha, soloDia: false, en: cuenta, calendario: calendario)
        }
        if diaFecha >= diaInicial {
            return propias
                .filter { !incluida($0) && calendario.startOfDay(for: $0.fecha) <= diaFecha }
                .reduce(Decimal(0)) { $0 + $1.flujo }
        }
        return -propias
            .filter { incluida($0) && calendario.startOfDay(for: $0.fecha) > diaFecha }
            .reduce(Decimal(0)) { $0 + $1.flujo }
    }

    /// El último instante del día de `fecha`. El efectivo cuenta las operaciones por días (como
    /// los movimientos), y las posiciones tienen que contar la misma operación en el mismo
    /// momento: una compra de hoy a las 12:00, mirada a las 10:00, ya ha pasado de efectivo a
    /// participaciones.
    static func finDelDia(_ fecha: Date, calendario: Calendar) -> Date {
        let inicio = calendario.startOfDay(for: fecha)
        let siguiente = calendario.date(byAdding: .day, value: 1, to: inicio) ?? inicio.addingTimeInterval(86_400)
        return siguiente.addingTimeInterval(-0.001)
    }

    /// Valor a una fecha de las posiciones guardadas en una cuenta.
    public static func valor(de cuentaID: UUID, datos: DatosCartera, al fecha: Date) -> Decimal {
        posiciones(datos, al: fecha)
            .filter { $0.activo.cuentaID == cuentaID }
            .reduce(Decimal(0)) { $0 + $1.valor }
    }

    /// El más reciente entre el último precio apuntado y el de la última compra o venta.
    static func ultimoPrecio(apuntado: PrecioActivo?, operacion: Operacion?) -> (valor: Decimal, fecha: Date)? {
        switch (apuntado, operacion) {
        case let (precio?, operacion?):
            precio.fecha >= operacion.fecha ? (precio.valor, precio.fecha) : (operacion.precio, operacion.fecha)
        case let (precio?, nil):
            (precio.valor, precio.fecha)
        case let (nil, operacion?):
            (operacion.precio, operacion.fecha)
        case (nil, nil):
            nil
        }
    }

    /// El orden en el que se aplican las operaciones: por fecha y, en el mismo instante, las
    /// compras antes que las ventas (comprar y vender el mismo día es vender lo comprado).
    static func vaAntes(_ a: Operacion, _ b: Operacion) -> Bool {
        a.fecha != b.fecha ? a.fecha < b.fecha : (a.tipo == .compra && b.tipo != .compra)
    }

    // MARK: Ventas sin participaciones

    /// La primera venta confirmada de un activo que vende más participaciones de las que había
    /// en ese momento, o `nil` si todas cuadran.
    public static func ventaDescubierta(de activoID: UUID, en operaciones: [Operacion]) -> VentaDescubierta? {
        let propias = operaciones
            .filter { $0.activoID == activoID && $0.estado == .confirmada && ($0.tipo == .compra || $0.tipo == .venta) }
            .sorted(by: vaAntes)
        var cantidad = Decimal(0)
        for operacion in propias {
            if operacion.tipo == .compra {
                cantidad += operacion.cantidad
            } else {
                if operacion.cantidad > cantidad { return VentaDescubierta(venta: operacion, disponibles: cantidad) }
                cantidad -= operacion.cantidad
            }
        }
        return nil
    }

    /// Lo que impide guardar `operacion` (nueva o cambiada, se reconoce por su `id`): que ella
    /// misma venda más de lo que había, o que deje sin participaciones a una venta posterior.
    /// Un descuadre que ya estaba y no cambia no impide guardar otras operaciones.
    public static func ventaDescubierta(alGuardar operacion: Operacion, en operaciones: [Operacion]) -> VentaDescubierta? {
        let antes = ventaDescubierta(de: operacion.activoID, en: operaciones)
        let despues = ventaDescubierta(
            de: operacion.activoID, en: operaciones.filter { $0.id != operacion.id } + [operacion])
        guard let despues else { return nil }
        return despues.venta.id == operacion.id || despues != antes ? despues : nil
    }

    /// Lo que impide borrar unas operaciones: que una venta posterior se quede sin las
    /// participaciones de una compra que se borra.
    public static func ventaDescubierta(alBorrar ids: Set<UUID>, de activoID: UUID, en operaciones: [Operacion]) -> VentaDescubierta? {
        let antes = ventaDescubierta(de: activoID, en: operaciones)
        let despues = ventaDescubierta(de: activoID, en: operaciones.filter { !ids.contains($0.id) })
        guard let despues else { return nil }
        return despues != antes ? despues : nil
    }

    static func confirmadas(_ operaciones: [Operacion], hasta fecha: Date) -> [Operacion] {
        operaciones.filter { $0.estado == .confirmada && $0.fecha <= fecha }
    }

    static func redondear(_ valor: Decimal, decimales: Int) -> Decimal {
        var entrada = valor
        var salida = Decimal()
        NSDecimalRound(&salida, &entrada, decimales, .plain)
        return salida
    }
}

extension Saldos {

    /// Saldo de una cuenta con sus inversiones: el efectivo, con lo que han movido las
    /// compras, ventas, dividendos y comisiones, más el valor de lo que tiene.
    public static func saldo(
        de cuenta: Cuenta,
        movimientos: [Movimiento],
        cartera: DatosCartera,
        al fecha: Date,
        calendario: Calendar = .madrid
    ) -> Decimal {
        saldo(de: cuenta, movimientos: movimientos, al: fecha, calendario: calendario)
            + Cartera.efectoEnCaja(de: cuenta, datos: cartera, al: fecha, calendario: calendario)
            + Cartera.valor(de: cuenta.id, datos: cartera, al: Cartera.finDelDia(fecha, calendario: calendario))
    }

    /// Patrimonio neto con las inversiones. Las posiciones sin cuenta también suman; las de
    /// cuentas que no se pasan (compartidas, archivadas) no.
    public static func patrimonioNeto(
        cuentas: [Cuenta],
        movimientos: [Movimiento],
        cartera: DatosCartera,
        al fecha: Date,
        calendario: Calendar = .madrid
    ) -> Decimal {
        let activas = cuentas.filter { !$0.archivada }
        let ids = Set(activas.map(\.id))
        let base = patrimonioNeto(cuentas: activas, movimientos: movimientos, al: fecha, calendario: calendario)
        let caja = activas.reduce(Decimal(0)) {
            $0 + Cartera.efectoEnCaja(de: $1, datos: cartera, al: fecha, calendario: calendario)
        }
        let valor = Cartera.posiciones(cartera, al: Cartera.finDelDia(fecha, calendario: calendario))
            .filter { posicion in posicion.activo.cuentaID.map { ids.contains($0) } ?? true }
            .reduce(Decimal(0)) { $0 + $1.valor }
        return base + caja + valor
    }

    /// Lo mismo que `saldo(de:movimientos:cartera:al:)` con los saldos ya preparados: para pedir
    /// muchos saldos de las mismas transacciones sin recorrerlas cada vez.
    public static func saldo(
        de cuenta: Cuenta,
        saldos: SaldosAlDia,
        cartera: DatosCartera,
        al fecha: Date,
        calendario: Calendar = .madrid
    ) -> Decimal {
        saldos.saldo(de: cuenta, al: fecha)
            + Cartera.efectoEnCaja(de: cuenta, datos: cartera, al: fecha, calendario: calendario)
            + Cartera.valor(de: cuenta.id, datos: cartera, al: Cartera.finDelDia(fecha, calendario: calendario))
    }

    /// Lo mismo que `patrimonioNeto(cuentas:movimientos:cartera:al:)` con los saldos ya preparados
    /// (de esas mismas cuentas): la evolución del patrimonio pide uno por mes.
    public static func patrimonioNeto(
        cuentas: [Cuenta],
        saldos: SaldosAlDia,
        cartera: DatosCartera,
        al fecha: Date,
        calendario: Calendar = .madrid
    ) -> Decimal {
        let activas = cuentas.filter { !$0.archivada }
        let ids = Set(activas.map(\.id))
        let base = activas.reduce(Decimal(0)) { $0 + saldos.saldo(de: $1, al: fecha) }
        let caja = activas.reduce(Decimal(0)) {
            $0 + Cartera.efectoEnCaja(de: $1, datos: cartera, al: fecha, calendario: calendario)
        }
        let valor = Cartera.posiciones(cartera, al: Cartera.finDelDia(fecha, calendario: calendario))
            .filter { posicion in posicion.activo.cuentaID.map { ids.contains($0) } ?? true }
            .reduce(Decimal(0)) { $0 + $1.valor }
        return base + caja + valor
    }
}
