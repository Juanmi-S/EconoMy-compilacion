import Foundation

/// Cuentas, categorías y transacciones inventadas.
public struct DatosInventados: Equatable, Sendable {
    public var cuentas: [Cuenta]
    public var categorias: [Categoria]
    public var movimientos: [Movimiento]
}

/// Genera miles de transacciones inventadas para medir el rendimiento sin datos reales
/// (TRD, Rendimiento). La misma semilla da siempre los mismos datos, ids incluidos.
public enum GeneradorDeDatos {
    /// Transacciones por mes, las de una economía con mucho pago pequeño.
    private static let porMes = 250

    /// - Parameters:
    ///   - cantidad: cuántas transacciones se quieren, exactas.
    ///   - hoy: la más reciente no pasa de esta fecha.
    public static func generar(movimientos cantidad: Int, hasta hoy: Date, semilla: UInt64 = 1) -> DatosInventados {
        var azar = Azar(semilla: semilla)
        let calendario = Calendar.madrid
        let meses = max(6, cantidad / porMes + 1)
        let mesActual = Mes(contiene: hoy)
        let primerDia = mesActual.desplazado(-(meses - 1)).inicio()

        let categorias: [Categoria] = Categoria.iniciales().map { categoria in
            var copia = categoria
            copia.id = azar.uuid()
            return copia
        }
        func categoria(_ nombre: String) -> UUID? { categorias.first { $0.nombre == nombre }?.id }

        let nomina = Cuenta(
            id: azar.uuid(), nombre: "Nómina", entidad: "Banco Azul", tipo: .corriente,
            saldoInicial: 2450, fechaSaldoInicial: primerDia, tarjetas: [Tarjeta(nombre: "Visa Azul", ultimos4: "1234")])
        let ahorro = Cuenta(
            id: azar.uuid(), nombre: "Ahorro", entidad: "Banco Verde", tipo: .remunerada,
            saldoInicial: 8000, fechaSaldoInicial: primerDia, tarjetas: [Tarjeta(nombre: "Visa Verde", ultimos4: "5678")])

        var movimientos: [Movimiento] = []
        movimientos.reserveCapacity(max(cantidad, 0))

        func fecha(_ mes: Mes, dia: Int, hora: Int) -> Date? {
            let componentes = DateComponents(year: mes.año, month: mes.numero, day: dia, hour: hora)
            guard let fecha = calendario.date(from: componentes), fecha <= hoy else { return nil }
            return fecha
        }

        // Lo que se repite cada mes: nómina, recibos, suscripciones y un traspaso al ahorro.
        for desplazamiento in 0..<meses where movimientos.count < cantidad {
            let mes = mesActual.desplazado(-desplazamiento)
            for fijo in fijos where movimientos.count < cantidad {
                guard let cuando = fecha(mes, dia: fijo.dia, hora: 9) else { continue }
                movimientos.append(Movimiento(
                    id: azar.uuid(), fecha: cuando, importe: Decimal(fijo.centimos) / 100,
                    conceptoOriginal: fijo.concepto, comercio: fijo.comercio, origen: .importacion,
                    cuentaID: nomina.id, categoriaID: categoria(fijo.categoria), origenCategoria: .regla))
            }
            if cantidad - movimientos.count >= 2, let cuando = fecha(mes, dia: 2, hora: 10) {
                let salida = azar.uuid()
                let entrada = azar.uuid()
                movimientos.append(Movimiento(
                    id: salida, fecha: cuando, importe: -200, conceptoOriginal: "TRANSFERENCIA A CUENTA AHORRO",
                    comercio: "Traspaso a Ahorro", origen: .importacion, cuentaID: nomina.id, transferenciaPar: entrada))
                movimientos.append(Movimiento(
                    id: entrada, fecha: cuando, importe: 200, conceptoOriginal: "TRANSFERENCIA RECIBIDA",
                    comercio: "Traspaso desde Nómina", origen: .importacion, cuentaID: ahorro.id, transferenciaPar: salida))
            }
        }

        // El resto, compras sueltas repartidas por todo el periodo.
        let segundos = max(1, Int(hoy.timeIntervalSince(primerDia)))
        while movimientos.count < cantidad {
            let compra = compras[azar.entero(menorQue: compras.count)]
            let centimos = compra.minimo + azar.entero(menorQue: compra.maximo - compra.minimo + 1)
            let cuando = hoy.addingTimeInterval(-Double(azar.entero(menorQue: segundos)))
            let tienda = 1000 + azar.entero(menorQue: 9000)
            let suerte = azar.entero(menorQue: 100)
            movimientos.append(Movimiento(
                id: azar.uuid(), fecha: cuando, importe: -Decimal(centimos) / 100,
                conceptoOriginal: "\(compra.comercio.uppercased()) \(tienda)", comercio: compra.comercio,
                origen: suerte < 70 ? .applePay : .importacion,
                estado: suerte < 3 ? .porRevisar : .confirmado,
                cuentaID: nomina.id, categoriaID: categoria(compra.categoria),
                origenCategoria: suerte < 80 ? .regla : .ia))
        }

        movimientos.sort { ($0.fecha, $0.id.uuidString) < ($1.fecha, $1.id.uuidString) }
        return DatosInventados(cuentas: [nomina, ahorro], categorias: categorias, movimientos: movimientos)
    }

    // MARK: Catálogo inventado

    private struct Fijo {
        let comercio: String
        let concepto: String
        let categoria: String
        let centimos: Int
        let dia: Int
    }

    private static let fijos: [Fijo] = [
        Fijo(comercio: "Empresa Ejemplo", concepto: "NOMINA EMPRESA EJEMPLO SL", categoria: "Nómina", centimos: 195_000, dia: 28),
        Fijo(comercio: "Alquiler", concepto: "RECIBO ALQUILER VIVIENDA", categoria: "Vivienda", centimos: -85_000, dia: 1),
        Fijo(comercio: "Luz y Gas Ibérica", concepto: "RECIBO LUZ Y GAS IBERICA", categoria: "Suministros", centimos: -6_840, dia: 5),
        Fijo(comercio: "Fibra Rápida", concepto: "RECIBO FIBRA RAPIDA", categoria: "Suministros", centimos: -3_990, dia: 7),
        Fijo(comercio: "Gimnasio Activo", concepto: "GIMNASIO ACTIVO CUOTA", categoria: "Suscripciones", centimos: -3_990, dia: 3),
        Fijo(comercio: "Streaming Plus", concepto: "STREAMING PLUS", categoria: "Suscripciones", centimos: -1_299, dia: 12),
        Fijo(comercio: "Música Total", concepto: "MUSICA TOTAL", categoria: "Suscripciones", centimos: -1_099, dia: 15),
        Fijo(comercio: "Seguros Tranquilos", concepto: "RECIBO SEGUROS TRANQUILOS", categoria: "Vivienda", centimos: -2_450, dia: 20),
    ]

    private struct Compra {
        let comercio: String
        let categoria: String
        let minimo: Int
        let maximo: Int
    }

    private static let compras: [Compra] = [
        Compra(comercio: "Super La Plaza", categoria: "Supermercado", minimo: 450, maximo: 9_500),
        Compra(comercio: "Super La Plaza", categoria: "Supermercado", minimo: 450, maximo: 9_500),
        Compra(comercio: "Mercado del Barrio", categoria: "Supermercado", minimo: 300, maximo: 4_000),
        Compra(comercio: "Panadería Trigo", categoria: "Supermercado", minimo: 120, maximo: 900),
        Compra(comercio: "Frutería Huerta", categoria: "Supermercado", minimo: 250, maximo: 1_800),
        Compra(comercio: "Café Central", categoria: "Restaurantes", minimo: 140, maximo: 650),
        Compra(comercio: "Café Central", categoria: "Restaurantes", minimo: 140, maximo: 650),
        Compra(comercio: "Restaurante El Puerto", categoria: "Restaurantes", minimo: 1_800, maximo: 7_500),
        Compra(comercio: "Pizzería Forno", categoria: "Restaurantes", minimo: 1_100, maximo: 3_800),
        Compra(comercio: "Bar La Esquina", categoria: "Restaurantes", minimo: 300, maximo: 2_400),
        Compra(comercio: "Gasolinera Ruta", categoria: "Transporte", minimo: 2_000, maximo: 7_000),
        Compra(comercio: "Metro Ciudad", categoria: "Transporte", minimo: 150, maximo: 1_220),
        Compra(comercio: "Taxi Ciudad", categoria: "Transporte", minimo: 600, maximo: 2_800),
        Compra(comercio: "Parking Centro", categoria: "Transporte", minimo: 180, maximo: 1_500),
        Compra(comercio: "Farmacia Salud", categoria: "Salud", minimo: 350, maximo: 4_200),
        Compra(comercio: "Dentista Sonrisa", categoria: "Salud", minimo: 4_000, maximo: 18_000),
        Compra(comercio: "Óptica Vista", categoria: "Salud", minimo: 1_500, maximo: 22_000),
        Compra(comercio: "Cine Estrella", categoria: "Ocio", minimo: 690, maximo: 2_400),
        Compra(comercio: "Librería Atenea", categoria: "Ocio", minimo: 900, maximo: 4_500),
        Compra(comercio: "Juguetes Peonza", categoria: "Regalos", minimo: 800, maximo: 6_000),
        Compra(comercio: "Floristería Pétalo", categoria: "Regalos", minimo: 1_200, maximo: 4_500),
        Compra(comercio: "Ropa Moda", categoria: "Compras", minimo: 1_500, maximo: 12_000),
        Compra(comercio: "Zapatería Paso", categoria: "Compras", minimo: 2_500, maximo: 11_000),
        Compra(comercio: "Ferretería Tornillo", categoria: "Compras", minimo: 300, maximo: 5_500),
        Compra(comercio: "Peluquería Corte", categoria: "Compras", minimo: 1_200, maximo: 4_500),
        Compra(comercio: "Hotel Costa", categoria: "Viajes", minimo: 6_000, maximo: 32_000),
        Compra(comercio: "Vuelos Sur", categoria: "Viajes", minimo: 4_500, maximo: 28_000),
        Compra(comercio: "Academia Idiomas", categoria: "Educación", minimo: 4_000, maximo: 9_000),
        Compra(comercio: "Veterinario Huella", categoria: "Otros", minimo: 2_500, maximo: 14_000),
        Compra(comercio: "Quiosco Prensa", categoria: "Otros", minimo: 150, maximo: 900),
    ]
}

/// Números al azar reproducibles (SplitMix64). No depende de `SystemRandomNumberGenerator`
/// ni de cómo reparte la biblioteca estándar, así que da lo mismo en Linux y en el iPhone.
struct Azar {
    private var estado: UInt64

    init(semilla: UInt64) {
        estado = semilla
    }

    mutating func siguiente() -> UInt64 {
        estado &+= 0x9E37_79B9_7F4A_7C15
        var z = estado
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Un entero entre 0 y `limite - 1`. Con `limite` menor que 1 devuelve 0.
    mutating func entero(menorQue limite: Int) -> Int {
        guard limite > 1 else { return 0 }
        return Int(siguiente() % UInt64(limite))
    }

    mutating func uuid() -> UUID {
        let a = siguiente()
        let b = siguiente()
        func octeto(_ valor: UInt64, _ posicion: UInt64) -> UInt8 {
            UInt8((valor >> (posicion * 8)) & 0xFF)
        }
        return UUID(uuid: (
            octeto(a, 0), octeto(a, 1), octeto(a, 2), octeto(a, 3), octeto(a, 4), octeto(a, 5), octeto(a, 6), octeto(a, 7),
            octeto(b, 0), octeto(b, 1), octeto(b, 2), octeto(b, 3), octeto(b, 4), octeto(b, 5), octeto(b, 6), octeto(b, 7)))
    }
}
