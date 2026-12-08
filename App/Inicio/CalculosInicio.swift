import EconoMyCore
import Foundation

/// Todo lo que calcula Inicio de una vez: patrimonio y su evolución, el mes, los presupuestos,
/// los pagos de la semana, el fondo de emergencia y las metas. Se guarda en una `Memoria` y
/// solo se repite cuando cambian los datos.
struct CalculosInicio {
    let datos: DatosInicio
    let presupuestos: [EstadoPresupuesto]
    let hayRecurrentes: Bool
    let proximos: [Recurrente]
    let fondo: FondoDeEmergencia?
    let metas: [ProgresoMeta]

    init(
        cuentas: [Cuenta], movimientos: [Movimiento], categorias: [Categoria], cartera: DatosCartera,
        presupuestos: [Presupuesto], metas: [Meta], ajustes: [AjusteRecurrente] = [],
        cuentaFondo: UUID?, mesesFondo: Int, hoy: Date
    ) {
        let datos = DatosInicio(cuentas: cuentas, movimientos: movimientos, categorias: categorias, cartera: cartera, hoy: hoy)
        let control = DatosDeControl(cuentas: cuentas, movimientos: movimientos, categorias: categorias, ajustes: ajustes)
        self.datos = datos
        self.presupuestos = CalculosPresupuestos.ordenados(
            Presupuestos.estado(
                de: presupuestos, mes: Mes(contiene: hoy), movimientos: control.personales,
                categorias: control.categorias, hoy: hoy),
            categorias: categorias)
        let recurrentes = control.recurrentes(hoy: hoy)
        hayRecurrentes = !recurrentes.isEmpty
        proximos = DetectorDeRecurrentes.proximos(recurrentes, hoy: hoy, dias: 7)
        fondo = cuentaFondo.map { id in
            Ahorro.fondoDeEmergencia(
                saldo: datos.saldos[id] ?? 0, movimientos: control.personales,
                categorias: control.categorias, hoy: hoy, objetivoMeses: mesesFondo)
        }
        self.metas = metas.map { meta in
            Ahorro.progreso(de: meta, ahorrado: meta.cuentaID.flatMap { datos.saldos[$0] } ?? 0, hoy: hoy)
        }
    }
}

extension CalculosInicio {
    /// Lo que Inicio lee del almacén para hacer sus cálculos.
    struct Guardado {
        var cuentas: [CuentaGuardada] = []
        var movimientos: [MovimientoGuardado] = []
        var categorias: [CategoriaGuardada] = []
        var presupuestos: [PresupuestoGuardado] = []
        var activos: [ActivoGuardado] = []
        var operaciones: [OperacionGuardada] = []
        var precios: [PrecioGuardado] = []
        var metas: [MetaGuardada] = []
        var ajustes: [AjusteRecurrenteGuardado] = []

        /// Cuántas transacciones están por revisar: para el aviso de arriba.
        var pendientes: Int { movimientos.count { $0.estado == .porRevisar } }

        /// `true` si todavía no ha llegado ningún pago de Apple Pay: se ofrece la guía del Atajo.
        var sinApplePay: Bool { !movimientos.contains { $0.origen == .applePay } }
    }

    /// Los cálculos de Inicio, repetidos solo si han cambiado los datos o el día. `cuentaFondo`
    /// es el identificador de la cuenta del fondo de emergencia tal como se guarda en los ajustes.
    ///
    /// `alMedir` es solo para el medidor de rendimiento: recibe cuánto tarda cada trozo («Pasar al
    /// núcleo», «Firma» y «Cálculo», este último solo si hay que calcular). No cambia nada de lo
    /// que se calcula.
    @MainActor
    static func de(
        _ guardado: Guardado, cuentaFondo: String, mesesFondo: Int, hoy: Date = .now,
        memoria: Memoria<CalculosInicio>, alMedir: ((String, Double) -> Void)? = nil
    ) -> CalculosInicio {
        let reloj = ContinuousClock()
        var desde = reloj.now
        func apuntar(_ trozo: String) {
            let ahora = reloj.now
            let pasado = ahora - desde
            alMedir?(trozo, Double(pasado.components.seconds) + Double(pasado.components.attoseconds) / 1e18)
            desde = ahora
        }
        let cuentas = guardado.cuentas.map(\.nucleo)
        let movimientos = guardado.movimientos.map(\.nucleo)
        let categorias = guardado.categorias.map(\.nucleo)
        let cartera = DatosCartera(
            activos: guardado.activos.map(\.nucleo), operaciones: guardado.operaciones.map(\.nucleo),
            precios: guardado.precios.map(\.nucleo))
        let limites = guardado.presupuestos.map(\.nucleo)
        let objetivos = guardado.metas.map(\.nucleo)
        let decididos = guardado.ajustes.map(\.nucleo)
        let fondo = guardado.cuentas.first { $0.id.uuidString == cuentaFondo }?.id
        apuntar("Pasar al núcleo")
        let firma = Firma.de(
            Calendar.madrid.startOfDay(for: hoy), cuentas, movimientos, categorias,
            cartera.activos, cartera.operaciones, cartera.precios, limites, objetivos, decididos, fondo, mesesFondo)
        apuntar("Firma")
        let resultado = memoria.valor(firma: firma) {
            let calculado = CalculosInicio(
                cuentas: cuentas, movimientos: movimientos, categorias: categorias,
                cartera: cartera, presupuestos: limites, metas: objetivos, ajustes: decididos,
                cuentaFondo: fondo, mesesFondo: mesesFondo, hoy: hoy)
            apuntar("Cálculo")
            return calculado
        }
        return resultado
    }
}
