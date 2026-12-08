import EconoMyCore
import Foundation
import SwiftData

// Solo en depuración: la compilación que se instala en el iPhone no lleva este código.
#if DEBUG

/// Datos de ejemplo para las capturas de pantalla: cinco meses de una economía típica,
/// con bancos ficticios y tickets de supermercado inventados. Siempre los mismos.
@MainActor
enum DatosDemo {

    /// Cestas de la compra: (descripción, cantidad, precio unitario en céntimos).
    private static let cestas: [[(String, Int, Int)]] = [
        [("LECHE ENTERA", 6, 95), ("HUEVOS DOCENA", 1, 290), ("PECHUGA POLLO", 1, 520), ("PLATANO", 1, 210),
         ("AGUA MINERAL 6X1,5L", 1, 210), ("DETERGENTE ROPA", 1, 750), ("GEL DUCHA", 1, 195), ("YOGUR NATURAL", 2, 140),
         ("ACEITE OLIVA 1L", 1, 895), ("CAFE MOLIDO", 1, 340), ("MACARRONES", 2, 95), ("ATUN PACK-3", 1, 315)],
        [("LECHE ENTERA", 6, 95), ("PAN DE MOLDE", 1, 145), ("TOMATE", 1, 190), ("REFRESCO NARANJA", 2, 120),
         ("SALMON FRESCO", 1, 780), ("PASTA DIENTES", 1, 225), ("CHAMPU", 1, 320), ("CAFE MOLIDO", 1, 340),
         ("PIZZA BARBACOA", 2, 295), ("MANZANA ROJA", 1, 282)],
        [("LECHE ENTERA", 6, 95), ("HUEVOS DOCENA", 1, 290), ("LAVAVAJILLAS LIMON", 1, 230), ("REFRESCO COLA 6X33CL", 1, 390),
         ("TERNERA FILETES", 1, 845), ("QUESO RALLADO", 1, 210), ("CAFE MOLIDO", 1, 340), ("ARROZ REDONDO", 1, 135)],
        [("LECHE ENTERA", 6, 95), ("PECHUGA POLLO", 1, 520), ("PAPEL HIGIENICO 12R", 1, 495), ("PLATANO", 1, 195),
         ("AGUA MINERAL 6X1,5L", 1, 210), ("YOGUR NATURAL", 2, 140), ("CAFE MOLIDO", 1, 340), ("GALLETAS MARIA", 1, 125),
         ("CERVEZA 12X33CL", 1, 640)],
    ]

    private static let cestaCarrefour: [(String, Int, Int)] = [
        ("REFRESCO COLA LATA", 3, 80), ("CHAMPU ANTICASPA", 2, 450), ("LAVAVAJILLAS 650ML", 1, 245),
        ("ARROZ LARGO 1KG", 3, 120), ("LECHE SEMIDESNATADA", 6, 99), ("QUESO CURADO 250G", 1, 580),
        ("JUEGO 6 VASOS", 1, 899),
    ]

    static func cargar(en contexto: ModelContext, hoy: Date = .now) {
        let categorias = Categoria.iniciales() + [
            Categoria(nombre: "Gastos de casa", icono: "person.2.fill", color: "#47909B", grupo: .necesidades, orden: 18),
        ]
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        func categoria(_ nombre: String) -> UUID? { categorias.first { $0.nombre == nombre }?.id }

        let calendario = Calendar.madrid
        let inicio = calendario.date(byAdding: .month, value: -5, to: hoy) ?? hoy
        let nomina = Cuenta(
            nombre: "Nómina", entidad: "Banco Azul", tipo: .corriente, saldoInicial: 2450, fechaSaldoInicial: inicio,
            tarjetas: [Tarjeta(nombre: "Visa Azul", ultimos4: "1234")])
        let ahorro = Cuenta(
            nombre: "Ahorro", entidad: "Banco Verde", tipo: .remunerada, saldoInicial: 8000,
            fechaSaldoInicial: inicio, tarjetas: [Tarjeta(nombre: "Visa Verde", ultimos4: "5678")])
        let conjunta = Cuenta(
            nombre: "Compartida", entidad: "Banco Sol", tipo: .corriente, saldoInicial: 320, fechaSaldoInicial: inicio,
            tarjetas: [Tarjeta(nombre: "Visa Sol", ultimos4: "9012")], compartida: true)
        contexto.insert(CuentaGuardada(nomina, orden: 0))
        contexto.insert(CuentaGuardada(ahorro, orden: 1))
        contexto.insert(CuentaGuardada(conjunta, orden: 2))

        var movimientos: [Movimiento] = []
        var tickets: [(Ticket, UUID)] = []

        func apuntar(_ mes: Mes, dia: Int, hora: Int = 13, centimos: Int, comercio: String,
                     categoria nombre: String, cuenta: Cuenta, origen: OrigenMovimiento = .manual) {
            guard let fecha = calendario.date(from: DateComponents(year: mes.año, month: mes.numero, day: dia, hour: hora)),
                  fecha <= hoy else { return }
            movimientos.append(Movimiento(
                fecha: fecha, importe: Decimal(centimos) / 100, comercio: comercio, origen: origen,
                cuentaID: cuenta.id, categoriaID: categoria(nombre)))
        }

        /// Una compra con su ticket: el pago y el ticket suman exactamente lo mismo.
        func comprar(_ mes: Mes, dia: Int, comercio: String, cesta: [(String, Int, Int)], cuenta: Cuenta) {
            guard let fecha = calendario.date(from: DateComponents(year: mes.año, month: mes.numero, day: dia, hour: 19)),
                  fecha <= hoy else { return }
            let lineas = cesta.map { descripcion, cantidad, precio in
                LineaTicket(
                    descripcion: descripcion, cantidad: Decimal(cantidad),
                    precioUnitario: cantidad > 1 ? Decimal(precio) / 100 : nil,
                    importe: Decimal(cantidad * precio) / 100)
            }
            let total = lineas.reduce(Decimal(0)) { $0 + $1.importe }
            let ultimos4 = cuenta.tarjetas.first?.ultimos4
            let pago = Movimiento(
                fecha: fecha, importe: -total, comercio: comercio, origen: .applePay,
                cuentaID: cuenta.id, categoriaID: categoria("Supermercado"), origenCategoria: .regla)
            movimientos.append(pago)
            tickets.append((Ticket(comercio: comercio, fecha: fecha, total: total, lineas: lineas, ultimos4Tarjeta: ultimos4), pago.id))
        }

        let restaurantes = [3250, 1480, 4600, 2290]
        var mes = Mes(contiene: inicio).siguiente
        var indice = 0
        while mes <= Mes(contiene: hoy) {
            apuntar(mes, dia: 1, hora: 9, centimos: 185_000, comercio: "Nómina", categoria: "Nómina", cuenta: nomina)
            apuntar(mes, dia: 2, centimos: -65_000, comercio: "Alquiler", categoria: "Vivienda", cuenta: nomina)
            apuntar(mes, dia: 5, centimos: -4_890, comercio: "Iberdrola", categoria: "Suministros", cuenta: nomina)
            apuntar(mes, dia: 8, centimos: -1_299, comercio: "Netflix", categoria: "Suscripciones", cuenta: ahorro)
            for (orden, dia) in [4, 11, 18, 25].enumerated() {
                comprar(mes, dia: dia, comercio: "Mercadona", cesta: cestas[(indice + orden) % cestas.count],
                        cuenta: orden.isMultiple(of: 2) ? nomina : ahorro)
            }
            comprar(mes, dia: 12, comercio: "Carrefour", cesta: cestaCarrefour, cuenta: ahorro)
            apuntar(mes, dia: 9, hora: 21, centimos: -restaurantes[indice % 4], comercio: "La Tagliatella",
                    categoria: "Restaurantes", cuenta: ahorro, origen: .applePay)
            apuntar(mes, dia: 21, hora: 14, centimos: -restaurantes[(indice + 1) % 4], comercio: "Bar Manolo",
                    categoria: "Restaurantes", cuenta: ahorro, origen: .applePay)
            apuntar(mes, dia: 14, centimos: -2_340, comercio: "Renfe", categoria: "Transporte", cuenta: nomina)
            apuntar(mes, dia: 15, centimos: -5_500, comercio: "Repsol", categoria: "Transporte", cuenta: ahorro, origen: .applePay)
            apuntar(mes, dia: 27, centimos: -3_999, comercio: "Amazon", categoria: "Compras", cuenta: ahorro)
            apuntar(mes, dia: 28, hora: 8, centimos: 1_642, comercio: "Intereses", categoria: "Intereses", cuenta: ahorro)

            // Cuenta conjunta: aportaciones distintas (600 y 400) y gastos comunes.
            if let fecha = calendario.date(from: DateComponents(year: mes.año, month: mes.numero, day: 1, hour: 11)), fecha <= hoy {
                movimientos.append(Movimiento(fecha: fecha, importe: -600, comercio: "Aportación a la cuenta compartida",
                                              cuentaID: nomina.id, categoriaID: categoria("Gastos de casa"), origenCategoria: .usuario))
                movimientos.append(Movimiento(fecha: fecha, importe: 600, comercio: "Tu aportación",
                                              cuentaID: conjunta.id, aportante: .yo))
                movimientos.append(Movimiento(fecha: fecha, importe: 400, comercio: "Aportación de tu pareja",
                                              cuentaID: conjunta.id, aportante: .pareja))
            }
            apuntar(mes, dia: 6, centimos: -12_480, comercio: "Mercadona", categoria: "Supermercado", cuenta: conjunta, origen: .applePay)
            apuntar(mes, dia: 10, centimos: -8_530, comercio: "Endesa", categoria: "Suministros", cuenta: conjunta)
            apuntar(mes, dia: 16, hora: 20, centimos: -2_400, comercio: "Cines Yelmo", categoria: "Ocio", cuenta: conjunta, origen: .applePay)
            apuntar(mes, dia: 20, centimos: -9_515, comercio: "Mercadona", categoria: "Supermercado", cuenta: conjunta, origen: .applePay)
            apuntar(mes, dia: 24, hora: 21, centimos: -5_600, comercio: "Telepizza", categoria: "Restaurantes", cuenta: conjunta, origen: .applePay)

            // Transferencia mensual de Nómina a Ahorro: no es gasto ni ingreso.
            if let fecha = calendario.date(from: DateComponents(year: mes.año, month: mes.numero, day: 3, hour: 10)), fecha <= hoy {
                let salida = UUID(), entrada = UUID()
                movimientos.append(Movimiento(id: salida, fecha: fecha, importe: -300, comercio: "Transferencia a Ahorro",
                                              cuentaID: nomina.id, transferenciaPar: entrada))
                movimientos.append(Movimiento(id: entrada, fecha: fecha, importe: 300, comercio: "Transferencia desde Nómina",
                                              cuentaID: ahorro.id, transferenciaPar: salida))
            }
            mes = mes.siguiente
            indice += 1
        }

        // Hito 4: una cuenta de inversión con dos planes mensuales y un bitcoin, y una hucha para un viaje.
        let inversion = Cuenta(
            nombre: "Inversiones", entidad: "Bróker Norte", tipo: .inversion, saldoInicial: 0, fechaSaldoInicial: inicio)
        let hucha = Cuenta(
            nombre: "Hucha viaje", entidad: "Banco Verde", tipo: .remunerada, saldoInicial: 1050, fechaSaldoInicial: inicio)
        contexto.insert(CuentaGuardada(inversion, orden: 3))
        contexto.insert(CuentaGuardada(hucha, orden: 4))
        movimientos += inversionesDemo(
            en: contexto, desde: inicio, hoy: hoy, nomina: nomina, ahorro: ahorro,
            inversion: inversion, hucha: hucha)

        // Un pago de hace una hora que aún no tiene categoría.
        movimientos.append(Movimiento(
            fecha: hoy.addingTimeInterval(-3600), importe: Decimal(-320) / 100, conceptoOriginal: "CAFETERIA CENTRAL",
            comercio: "Cafeteria Central", origen: .applePay, estado: .porRevisar, cuentaID: ahorro.id))

        // Los tres últimos pagos con Apple Pay quedan por revisar, con la categoría sugerida
        // por la IA o por una regla.
        let ultimosApplePay = movimientos.filter { $0.origen == .applePay && $0.categoriaID != nil }
            .sorted { $0.fecha > $1.fecha }.prefix(3).map(\.id)
        for movimiento in movimientos {
            var copia = movimiento
            if ultimosApplePay.contains(movimiento.id) {
                copia.estado = .porRevisar
                copia.origenCategoria = ["Mercadona", "Carrefour"].contains(copia.comercio) ? .regla : .ia
            }
            contexto.insert(MovimientoGuardado(copia))
        }
        for (ticket, movimientoID) in tickets {
            contexto.insert(TicketGuardado(ticket, movimientoID: movimientoID))
        }

        // Presupuestos: unos holgados, uno cerca del límite y uno pasado algunos meses.
        for (nombre, limite) in [("Supermercado", 250), ("Restaurantes", 50), ("Transporte", 120), ("Compras", 60), ("Suscripciones", 15)] {
            if let id = categoria(nombre) {
                contexto.insert(PresupuestoGuardado(Presupuesto(categoriaID: id, limite: Decimal(limite))))
            }
        }

        for (patron, nombre) in [("Mercadona", "Supermercado"), ("Netflix", "Suscripciones"), ("Iberdrola", "Suministros")] {
            if let id = categoria(nombre) {
                contexto.insert(ReglaGuardada(Regla(patron: patron, categoriaID: id)))
            }
        }
        contexto.guardar()
    }

    /// Activos, operaciones, precios, planes y la meta del viaje. Devuelve las transferencias que
    /// llevan el dinero a la cuenta de inversión y a la hucha.
    private static func inversionesDemo(
        en contexto: ModelContext, desde inicio: Date, hoy: Date,
        nomina: Cuenta, ahorro: Cuenta, inversion: Cuenta, hucha: Cuenta
    ) -> [Movimiento] {
        let calendario = Calendar.madrid
        func dia(_ mes: Mes, _ dia: Int, _ hora: Int) -> Date? {
            calendario.date(from: DateComponents(year: mes.año, month: mes.numero, day: dia, hour: hora))
        }
        func seisDecimales(_ valor: Decimal) -> Decimal {
            var entrada = valor
            var salida = Decimal()
            NSDecimalRound(&salida, &entrada, 6, .plain)
            return salida
        }
        func transferencia(_ importe: Decimal, de origen: Cuenta, a destino: Cuenta, el fecha: Date) -> [Movimiento] {
            let salida = UUID(), entrada = UUID()
            return [
                Movimiento(id: salida, fecha: fecha, importe: -importe, comercio: "Transferencia a \(destino.nombre)",
                           cuentaID: origen.id, transferenciaPar: entrada),
                Movimiento(id: entrada, fecha: fecha, importe: importe, comercio: "Transferencia desde \(origen.nombre)",
                           cuentaID: destino.id, transferenciaPar: salida),
            ]
        }
        func precios(_ textos: [String]) -> [Decimal] {
            textos.map { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
        }

        let msci = Activo(isin: "IE00B4L5Y983", nombre: "MSCI World", tipo: .etf, cuentaID: inversion.id)
        let emergentes = Activo(isin: "IE00BKM4GZ66", nombre: "Mercados emergentes", tipo: .etf, cuentaID: inversion.id)
        let bitcoin = Activo(nombre: "Bitcoin", tipo: .cripto, cuentaID: inversion.id)
        for activo in [msci, emergentes, bitcoin] { contexto.insert(ActivoGuardado(activo)) }

        let primerMes = Mes(contiene: inicio).siguiente
        let planes = [
            (PlanDeInversion(activoID: msci.id, importe: 150, dia: 1, inicio: primerMes.inicio(), generadoHasta: hoy),
             precios(["95.6", "96.4", "97.1", "96.2", "98.4", "99.3"])),
            (PlanDeInversion(activoID: emergentes.id, importe: 50, dia: 1, inicio: primerMes.inicio(), generadoHasta: hoy),
             precios(["31.6", "31.9", "32.3", "31.8", "32.4", "32.7"])),
        ]
        for (plan, _) in planes { contexto.insert(PlanGuardado(plan)) }

        // La posición de antes de dar de alta la cuenta: no mueve su efectivo.
        if let antes = calendario.date(byAdding: .day, value: -15, to: inicio) {
            contexto.insert(OperacionGuardada(Operacion(
                activoID: msci.id, fecha: antes, tipo: .compra, cantidad: 40, precio: precios(["94.8"])[0])))
        }

        var movimientos: [Movimiento] = []
        var mes = primerMes
        var indice = 0
        while mes <= Mes(contiene: hoy) {
            guard let uno = dia(mes, 1, 12), uno <= hoy else { break }
            if let diez = dia(mes, 1, 10) {
                movimientos += transferencia(200, de: nomina, a: inversion, el: diez)
                movimientos += transferencia(100, de: nomina, a: hucha, el: diez)
            }
            let enCurso = mes == Mes(contiene: hoy)
            for (plan, lista) in planes {
                let base = lista[min(indice, lista.count - 1)]
                // El precio real de la compra es algo distinto del último conocido.
                let precio = enCurso ? base : Dinero.redondear(base * precios(["1.004"])[0])
                contexto.insert(OperacionGuardada(Operacion(
                    activoID: plan.activoID, fecha: uno, tipo: .compra, cantidad: seisDecimales(plan.importe / precio),
                    precio: precio, estado: enCurso ? .pendiente : .confirmada, planID: plan.id)))
                if let cierre = dia(mes, 28, 18), cierre <= hoy {
                    contexto.insert(PrecioGuardado(PrecioActivo(
                        activoID: plan.activoID, fecha: cierre, valor: lista[min(indice + 1, lista.count - 1)])))
                }
            }
            if indice == 1, let compra = dia(mes, 10, 18), let traspaso = dia(mes, 9, 10) {
                movimientos += transferencia(200, de: ahorro, a: inversion, el: traspaso)
                contexto.insert(OperacionGuardada(Operacion(
                    activoID: bitcoin.id, fecha: compra, tipo: .compra, cantidad: precios(["0.0038"])[0],
                    precio: 52000, gastos: 1)))
            }
            mes = mes.siguiente
            indice += 1
        }
        if let ultimo = calendario.date(byAdding: .day, value: -3, to: hoy) {
            contexto.insert(PrecioGuardado(PrecioActivo(activoID: bitcoin.id, fecha: ultimo, valor: 55800)))
        }

        let limite = calendario.date(byAdding: .month, value: 7, to: hoy) ?? hoy
        contexto.insert(MetaGuardada(Meta(
            nombre: "Viaje a Japón", objetivo: 3000, fechaLimite: limite, cuentaID: hucha.id, icono: "airplane")))
        UserDefaults.standard.set(ahorro.id.uuidString, forKey: FondoGuardado.claveCuenta)
        UserDefaults.standard.set("etf=0.9;cripto=0.1", forKey: RepartoObjetivo.clave)
        return movimientos
    }

    /// Un extracto inventado de una cuenta en el mes pasado, para las capturas de la importación:
    /// lo que ya está en la app (con los textos y fechas que pondría el banco) y cinco líneas
    /// que faltan.
    static func extracto(de cuenta: Cuenta, movimientos: [Movimiento], hoy: Date = .now) -> Extracto {
        let calendario = Calendar.madrid
        let mes = Mes(contiene: hoy).anterior
        let conceptos = [
            "Nómina": "NOMINA EMPRESA EJEMPLO SL", "Alquiler": "TRANSFERENCIA ALQUILER PISO",
            "Iberdrola": "RECIBO IBERDROLA CLIENTES", "Renfe": "COMPRA TARJ. 1234 RENFE VIAJEROS",
            "Mercadona": "COMPRA TARJ. 1234 MERCADONA VALENCIA",
            "Aportación a la cuenta compartida": "TRANSFERENCIA A CUENTA COMPARTIDA",
            "Transferencia a Ahorro": "TRASPASO A CUENTA AHORRO",
        ]
        func mediodia(_ fecha: Date, mas dias: Int = 0) -> Date {
            let dia = calendario.date(byAdding: .day, value: dias, to: calendario.startOfDay(for: fecha)) ?? fecha
            return calendario.date(byAdding: .hour, value: 12, to: dia) ?? fecha
        }

        var lineas = movimientos
            .filter { $0.cuentaID == cuenta.id && mes.contiene($0.fecha) && $0.origen != .importacion }
            .map { movimiento in
                LineaExtracto(
                    fecha: mediodia(movimiento.fecha, mas: movimiento.origen == .applePay ? 1 : 0),
                    importe: movimiento.importe,
                    concepto: conceptos[movimiento.comercio] ?? movimiento.comercio.uppercased())
            }
        let faltan: [(Int, Int, String)] = [
            (2, -300, "COMISION MANTENIMIENTO"), (9, 1_500, "BIZUM RECIBIDO DE LUCIA"),
            (12, -2_350, "RECIBO SEGURO HOGAR"), (19, -1_890, "COMPRA ONLINE LIBRERIA CENTRAL"),
            (26, -5_000, "REINTEGRO CAJERO"),
        ]
        for (dia, centimos, concepto) in faltan {
            if let fecha = calendario.date(from: DateComponents(year: mes.año, month: mes.numero, day: dia, hour: 12)) {
                lineas.append(LineaExtracto(fecha: fecha, importe: Decimal(centimos) / 100, concepto: concepto))
            }
        }
        lineas.sort { $0.fecha < $1.fecha }

        let inicial = Saldos.saldo(de: cuenta, movimientos: movimientos, al: mes.inicio().addingTimeInterval(-1))
        let final = lineas.reduce(inicial) { $0 + $1.importe }
        return Extracto(
            cuenta: "3058 0001 1234567890", desde: mes.inicio(), hasta: mes.siguiente.inicio().addingTimeInterval(-1),
            saldoInicial: inicial, saldoFinal: final, lineas: lineas)
    }

    /// Un pago con Apple Pay que ha llegado del Atajo con una tarjeta que no es de ninguna
    /// cuenta: se queda sin cuenta, y la app pide asociar la tarjeta al abrirse.
    static func pagoConTarjeta(_ tarjeta: String, en contexto: ModelContext, hoy: Date = .now) {
        contexto.insert(MovimientoGuardado(Movimiento(
            fecha: hoy.addingTimeInterval(-600), importe: Decimal(string: "-12.5") ?? -12, comercio: "Kiosco",
            origen: .applePay, estado: .porRevisar, tarjeta: tarjeta)))
        contexto.guardar()
    }

    /// Un ticket leído para la captura de la pantalla de importación.
    static var ticketLeido: TicketLeido {
        let fecha = Calendar.madrid.date(byAdding: .hour, value: -2, to: .now) ?? .now
        let lineas = cestas[0].map { descripcion, cantidad, precio in
            LineaTicket(descripcion: descripcion, cantidad: Decimal(cantidad),
                        precioUnitario: cantidad > 1 ? Decimal(precio) / 100 : nil,
                        importe: Decimal(cantidad * precio) / 100)
        }
        let total = lineas.reduce(Decimal(0)) { $0 + $1.importe }
        return TicketLeido(
            ticket: Ticket(comercio: "Mercadona", fecha: fecha, total: total, lineas: lineas, ultimos4Tarjeta: "1234"),
            texto: "", archivo: Data(), tipoArchivo: "pdf", metodo: .lectorPropio)
    }
}
#endif
