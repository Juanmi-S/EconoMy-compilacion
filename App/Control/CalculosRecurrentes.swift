import EconoMyCore
import Foundation

/// Todo lo que calcula la pantalla de Pagos recurrentes: los que detecta la app en las
/// transacciones (lo más caro), cómo quedan con lo que el usuario ha decidido y los descartados.
/// Se guarda en una `Memoria` y solo se repite cuando cambian los datos.
struct CalculosRecurrentes {
    /// Los que la app detecta sola, antes de lo decidido por el usuario.
    let detectados: [Recurrente]
    /// Los detectados por su identificador, para abrir el formulario de uno.
    let porID: [String: Recurrente]
    /// Los pagos como los quiere el usuario, separados en suscripciones, recibos e ingresos.
    let grupos: GruposDeRecurrentes
    /// Los que el usuario descartó, con su ajuste, para poder recuperarlos.
    let descartados: [(recurrente: Recurrente, ajuste: AjusteRecurrente)]

    init(
        cuentas: [Cuenta], movimientos: [Movimiento], categorias: [Categoria],
        ajustes: [AjusteRecurrente], hoy: Date
    ) {
        let datos = DatosDeControl(cuentas: cuentas, movimientos: movimientos, categorias: categorias, ajustes: ajustes)
        let encontrados = datos.detectados(hoy: hoy)
        detectados = encontrados
        porID = Dictionary(encontrados.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
        let segunElUsuario: [Recurrente] = AjustesRecurrentes.aplicar(ajustes, a: encontrados, hoy: hoy)
        grupos = DetectorDeRecurrentes.agrupar(segunElUsuario, categorias: datos.categorias)
        descartados = AjustesRecurrentes.descartados(ajustes, de: encontrados)
    }
}

extension CalculosRecurrentes {
    /// Los cálculos de Pagos recurrentes, repetidos solo si ha cambiado algo de lo que dependen.
    ///
    /// La firma incluye todo lo que lee el cálculo: el día de hoy (la próxima fecha de cada
    /// pago), las cuentas (cuáles son compartidas), las transacciones, las categorías (qué es
    /// una suscripción) y lo decidido por el usuario (descartados, corregidos y manuales).
    @MainActor
    static func de(
        cuentas: [CuentaGuardada], movimientos: [MovimientoGuardado], categorias: [CategoriaGuardada],
        ajustes: [AjusteRecurrenteGuardado], hoy: Date = .now, memoria: Memoria<CalculosRecurrentes>
    ) -> CalculosRecurrentes {
        let nucleo = (
            cuentas: cuentas.map(\.nucleo), movimientos: movimientos.map(\.nucleo),
            categorias: categorias.map(\.nucleo), ajustes: ajustes.map(\.nucleo))
        let firma = Firma.de(
            Calendar.madrid.startOfDay(for: hoy), nucleo.cuentas, nucleo.movimientos,
            nucleo.categorias, nucleo.ajustes)
        return memoria.valor(firma: firma) {
            CalculosRecurrentes(
                cuentas: nucleo.cuentas, movimientos: nucleo.movimientos, categorias: nucleo.categorias,
                ajustes: nucleo.ajustes, hoy: hoy)
        }
    }
}
