import EconoMyCore
import Foundation

/// Lo que calcula la pantalla de Metas: el fondo de emergencia y cuánto lleva cada meta.
/// Se guarda en una `Memoria` y solo se repite cuando cambian los datos.
struct CalculosMetas {
    /// El fondo de la cuenta elegida, o `nil` si no hay ninguna elegida (o ya no existe).
    let fondo: FondoDeEmergencia?
    /// Cuánto lleva cada meta, por el identificador de la meta.
    let progresos: [UUID: ProgresoMeta]

    init(
        cuentas: [Cuenta], movimientos: [Movimiento], categorias: [Categoria], cartera: DatosCartera,
        metas: [Meta], cuentaFondo: UUID?, mesesFondo: Int, hoy: Date
    ) {
        // Lo ahorrado en una cuenta es su saldo, contando lo que valen sus inversiones.
        func saldo(de id: UUID?) -> Decimal? {
            guard let cuenta = cuentas.first(where: { $0.id == id }) else { return nil }
            return Saldos.saldo(de: cuenta, movimientos: movimientos, cartera: cartera, al: hoy)
        }
        if let cuentaFondo, let saldoDelFondo = saldo(de: cuentaFondo) {
            let personales = CuentasCompartidas.personales(cuentas: cuentas, movimientos: movimientos).movimientos
            fondo = Ahorro.fondoDeEmergencia(
                saldo: saldoDelFondo, movimientos: personales,
                categorias: categorias, hoy: hoy, objetivoMeses: mesesFondo)
        } else {
            fondo = nil
        }
        let progreso: [(UUID, ProgresoMeta)] = metas.map { meta in
            (meta.id, Ahorro.progreso(de: meta, ahorrado: saldo(de: meta.cuentaID) ?? 0, hoy: hoy))
        }
        progresos = Dictionary(progreso, uniquingKeysWith: { primero, _ in primero })
    }
}

extension CalculosMetas {
    /// Los cálculos de Metas, repetidos solo si ha cambiado algo de lo que dependen.
    /// `cuentaFondo` es el identificador de la cuenta del fondo tal como se guarda en los ajustes.
    ///
    /// La firma incluye todo lo que lee el cálculo: el día de hoy, las cuentas, las
    /// transacciones, las categorías, la cartera (activos, operaciones y precios, que cuentan
    /// en el saldo), las metas, la cuenta del fondo y los meses que debe cubrir.
    @MainActor
    static func de(
        cuentas: [CuentaGuardada], movimientos: [MovimientoGuardado], categorias: [CategoriaGuardada],
        activos: [ActivoGuardado], operaciones: [OperacionGuardada], precios: [PrecioGuardado],
        metas: [MetaGuardada], cuentaFondo: String, mesesFondo: Int, hoy: Date = .now,
        memoria: Memoria<CalculosMetas>
    ) -> CalculosMetas {
        let nucleo = (
            cuentas: cuentas.map(\.nucleo), movimientos: movimientos.map(\.nucleo),
            categorias: categorias.map(\.nucleo), metas: metas.map(\.nucleo))
        let cartera = DatosCartera(
            activos: activos.map(\.nucleo), operaciones: operaciones.map(\.nucleo), precios: precios.map(\.nucleo))
        let fondo = cuentas.first { $0.id.uuidString == cuentaFondo }?.id
        let firma = Firma.de(
            Calendar.madrid.startOfDay(for: hoy), nucleo.cuentas, nucleo.movimientos, nucleo.categorias,
            cartera.activos, cartera.operaciones, cartera.precios, nucleo.metas, fondo, mesesFondo)
        return memoria.valor(firma: firma) {
            CalculosMetas(
                cuentas: nucleo.cuentas, movimientos: nucleo.movimientos, categorias: nucleo.categorias,
                cartera: cartera, metas: nucleo.metas, cuentaFondo: fondo, mesesFondo: mesesFondo, hoy: hoy)
        }
    }
}
