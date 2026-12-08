import EconoMyCore
import Foundation
import SwiftData

/// Las consultas de transacciones que filtran en la base de datos. Una pantalla que solo
/// enseña un mes, una cuenta o lo que está por revisar no tiene por qué cargar todo.
enum Consultas {

    /// Lo que está en «Por revisar».
    static func porRevisar() -> Predicate<MovimientoGuardado> {
        let estado = EstadoMovimiento.porRevisar.rawValue
        return #Predicate<MovimientoGuardado> { $0.estadoRaw == estado }
    }

    /// Desde `desde` hasta justo antes de `hasta`.
    static func entre(_ desde: Date, _ hasta: Date) -> Predicate<MovimientoGuardado> {
        #Predicate<MovimientoGuardado> { $0.fecha >= desde && $0.fecha < hasta }
    }

    /// Las de un mes, con los mismos límites que `Mes.contiene`.
    static func delMes(_ mes: Mes) -> Predicate<MovimientoGuardado> {
        entre(mes.inicio(), mes.siguiente.inicio())
    }

    /// Entre dos fechas y de una categoría exacta (`nil`: las que no tienen categoría). Se
    /// escribe en dos formas porque `== nil` con un opcional capturado no es seguro en SwiftData:
    /// con categoría se compara con el identificador y sin ella, con el literal `nil`.
    static func entre(_ desde: Date, _ hasta: Date, categoria: UUID?) -> Predicate<MovimientoGuardado> {
        if let categoria {
            let id: UUID? = categoria
            return #Predicate<MovimientoGuardado> { $0.categoriaID == id && $0.fecha >= desde && $0.fecha < hasta }
        }
        return #Predicate<MovimientoGuardado> { $0.categoriaID == nil && $0.fecha >= desde && $0.fecha < hasta }
    }

    /// Las de los `dias` días de cada lado de `dia` (el propio día incluido), de medianoche a
    /// medianoche. Para buscar el pago que casa con un ticket sin cargar todas.
    static func alrededorDe(_ dia: Date, dias: Int, calendario: Calendar = .madrid) -> Predicate<MovimientoGuardado> {
        let inicio = calendario.startOfDay(for: dia)
        let desde = calendario.date(byAdding: .day, value: -dias, to: inicio) ?? inicio
        let hasta = calendario.date(byAdding: .day, value: dias + 1, to: inicio) ?? inicio
        return entre(desde, hasta)
    }

    /// Una cuenta que no existe: para pedir «ninguna transacción» con el mismo filtro. Es siempre
    /// la misma, para que la consulta no cambie cada vez que la pantalla se vuelve a crear.
    static let cuentaQueNoExiste = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))

    /// Todas las de una cuenta.
    static func deLaCuenta(_ cuenta: UUID) -> Predicate<MovimientoGuardado> {
        let id: UUID? = cuenta
        return #Predicate<MovimientoGuardado> { $0.cuentaID == id }
    }

    /// Las de una cuenta en un mes.
    static func deLaCuenta(_ cuenta: UUID, en mes: Mes) -> Predicate<MovimientoGuardado> {
        let id: UUID? = cuenta
        let desde = mes.inicio()
        let hasta = mes.siguiente.inicio()
        return #Predicate<MovimientoGuardado> { $0.cuentaID == id && $0.fecha >= desde && $0.fecha < hasta }
    }

    /// La más reciente de un origen (el último pago con Apple Pay, por ejemplo).
    static func ultima(conOrigen origen: OrigenMovimiento) -> FetchDescriptor<MovimientoGuardado> {
        let crudo = origen.rawValue
        var descriptor = FetchDescriptor<MovimientoGuardado>(
            predicate: #Predicate<MovimientoGuardado> { $0.origenRaw == crudo },
            sortBy: [SortDescriptor(\.fecha, order: .reverse)])
        descriptor.fetchLimit = 1
        return descriptor
    }

    /// Una cualquiera: para saber si hay alguna transacción sin cargarlas todas.
    static var unaCualquiera: FetchDescriptor<MovimientoGuardado> {
        var descriptor = FetchDescriptor<MovimientoGuardado>()
        descriptor.fetchLimit = 1
        return descriptor
    }
}
