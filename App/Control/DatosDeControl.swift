import EconoMyCore
import Foundation
import SwiftData
import UserNotifications

/// Lo que usan presupuestos y pagos recurrentes: solo lo personal, sin las cuentas
/// compartidas, igual que Inicio y Estadísticas.
struct DatosDeControl {
    let personales: [Movimiento]
    let categorias: [Categoria]
    /// Lo que el usuario ha decidido sobre sus pagos recurrentes.
    let ajustes: [AjusteRecurrente]

    init(cuentas: [Cuenta], movimientos: [Movimiento], categorias: [Categoria], ajustes: [AjusteRecurrente] = []) {
        personales = CuentasCompartidas.personales(cuentas: cuentas, movimientos: movimientos).movimientos
        self.categorias = categorias
        self.ajustes = ajustes
    }

    @MainActor
    init(contexto: ModelContext) {
        let cuentas = contexto.leer(FetchDescriptor<CuentaGuardada>())
        let movimientos = contexto.leer(FetchDescriptor<MovimientoGuardado>())
        let categorias = contexto.leer(FetchDescriptor<CategoriaGuardada>())
        let ajustes = contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>())
        self.init(
            cuentas: cuentas.map(\.nucleo),
            movimientos: movimientos.map(\.nucleo),
            categorias: categorias.map(\.nucleo),
            ajustes: ajustes.map(\.nucleo))
    }

    /// Los que la app encuentra sola en las transacciones, antes de lo que el usuario ha decidido.
    func detectados(hoy: Date = .now) -> [Recurrente] {
        DetectorDeRecurrentes.detectar(en: personales, hoy: hoy)
    }

    /// Los pagos recurrentes como los quiere el usuario: sin los que descartó, con lo que
    /// corrigió y con los que añadió a mano. Es lo que ven la lista, Inicio y los avisos.
    func recurrentes(hoy: Date = .now) -> [Recurrente] {
        AjustesRecurrentes.aplicar(ajustes, a: detectados(hoy: hoy), hoy: hoy)
    }
}
