import EconoMyCore
import Foundation

/// Las secciones de «Más detalle» en Estadísticas (DESIGN.md): cada una es una fila con un dato
/// que la resume y abre su propia pantalla.
enum SeccionInforme: String, CaseIterable, Identifiable, Hashable {
    case categorias, compra, ingresosYGastos, ahorro, ritmo, reparto, comercios

    var id: String { rawValue }

    /// El nombre de la fila en «Más detalle».
    var nombre: String {
        switch self {
        case .categorias: "Gastos por categoría"
        case .compra: "La compra"
        case .ingresosYGastos: "Ingresos y gastos"
        case .ahorro: "Ahorro por mes"
        case .ritmo: "Ritmo de gasto"
        case .reparto: "Reparto 50/30/20"
        case .comercios: "Dónde más gastas"
        }
    }

    /// El título de su pantalla: el mismo nombre que su fila, para que se sepa adónde se ha ido.
    var titulo: String { nombre }

    var icono: String {
        switch self {
        case .categorias: "square.grid.2x2"
        case .compra: "cart"
        case .ingresosYGastos: "chart.bar"
        case .ahorro: "arrow.down.left"
        case .ritmo: "arrow.up.right"
        case .reparto: "percent"
        case .comercios: "bag"
        }
    }

    /// El ritmo de gasto compara un mes con el anterior: solo tiene sentido al ver un mes.
    func disponible(en tipo: TipoPeriodo) -> Bool {
        self != .ritmo || tipo == .mes
    }

    /// El dato que resume la sección en su fila.
    func resumen(_ datos: DatosPeriodo) -> String {
        let informes = datos.informes
        switch self {
        case .categorias:
            guard let primera = informes.porCategoria.first, informes.resumen.gastos > 0 else {
                return "Sin gastos en este periodo"
            }
            let nombre = primera.categoriaID.flatMap { datos.nombresDeCategoria[$0] } ?? "Sin categoría"
            return "\(nombre): \(Formato.porcentaje(primera.total / informes.resumen.gastos)) del gasto"
        case .compra:
            guard let primero = datos.porTipo.first, datos.totalCompras > 0 else { return "Importa tickets para verlo" }
            let tickets = datos.tickets.count == 1 ? "1 ticket" : "\(datos.tickets.count) tickets"
            return "\(primero.tipo.nombre): \(Formato.porcentaje(primero.gasto / datos.totalCompras)) de \(tickets)"
        case .ingresosYGastos:
            return informes.mediaMensual(\.gastos).map { "Gasto medio: \(Formato.dinero($0)) al mes" }
                ?? "Aún no hay meses cerrados"
        case .ahorro:
            return informes.mediaMensual(\.ahorro).map { "Ahorro medio: \(Formato.dinero($0)) al mes" }
                ?? "Aún no hay meses cerrados"
        case .ritmo:
            return informes.ritmo?.corto ?? ""
        case .reparto:
            let reparto = informes.reparto
            guard reparto.ingresos > 0 else { return "Sin ingresos en este periodo" }
            // El objetivo ya está en el nombre de la fila: aquí, qué es cada parte y cuánto lleva.
            let partes = [("Necesidades", reparto.necesidades), ("caprichos", reparto.caprichos), ("ahorro", reparto.ahorro)]
                .map { parte in "\(parte.0)\u{00A0}\(reparto.fraccion(parte.1).map(Formato.porcentaje) ?? "—")" }
            return partes.joined(separator: ", ")
        case .comercios:
            guard let primero = informes.comercios.first else { return "Sin gastos en este periodo" }
            return "\(primero.comercio): \(Formato.dinero(primero.total))"
        }
    }
}
