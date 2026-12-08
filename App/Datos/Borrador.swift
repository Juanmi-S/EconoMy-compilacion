import EconoMyCore
import Foundation
import SwiftData

/// El único borrado de la app. Pregunta al núcleo (`Borrados`) qué arrastra cada borrado y lo
/// aplica entero al almacén, para que no quede nada apuntando a algo que ya no existe.
@MainActor
enum Borrador {

    /// Qué pasaría al borrar: lo que se va con ello, lo que cambia y, si no se puede, por qué.
    static func efecto(de borrable: Borrable, en contexto: ModelContext) -> EfectoDeBorrado {
        // Para una transacción, el núcleo solo mira ella, las que la tienen de pareja y sus
        // tickets: no hace falta cargar nada más.
        if case let .movimiento(id) = borrable, let acotados = datosDeLosMovimientos([id], en: contexto) {
            return Borrados.efecto(de: borrable, en: acotados)
        }
        return Borrados.efecto(de: borrable, en: datos(contexto))
    }

    /// Con más identificadores que estos, pedirlos uno a uno o en una lista a la base de datos
    /// ya no compensa (borrar una categoría o una cuenta puede nombrar miles de transacciones):
    /// se recorren todas, como siempre.
    static let umbralDeIdentificadores = 300

    /// Borra y guarda. Devuelve por qué no se ha podido, o `nil` si se ha borrado (si falla el
    /// guardado, lo dice la alerta de siempre y no se borra nada).
    @discardableResult
    static func borrar(_ borrable: Borrable, en contexto: ModelContext) -> ImpedimentoDeBorrado? {
        let efecto = efecto(de: borrable, en: contexto)
        if let impedimento = efecto.impedimento { return impedimento }
        aplicar(efecto, en: contexto)
        return nil
    }

    /// Varias transacciones a la vez, cada una con su ticket y su pareja de traspaso.
    static func borrar(movimientos ids: Set<UUID>, en contexto: ModelContext) {
        let base = datosDeLosMovimientos(ids, en: contexto) ?? datos(contexto)
        aplicar(Borrados.efecto(deLosMovimientos: ids, en: base), en: contexto)
    }

    /// Lo único que el núcleo mira al borrar transacciones (`Borrados.efecto(deLosMovimientos:)`
    /// y el caso `.movimiento`): las propias, las que las tienen de pareja de traspaso y los
    /// tickets que cuelgan de ellas. El efecto es el mismo que con todos los datos. `nil` si son
    /// demasiadas para pedirlas así (`umbralDeIdentificadores`).
    static func datosDeLosMovimientos(_ ids: Set<UUID>, en contexto: ModelContext) -> CopiaDeSeguridad? {
        guard ids.count <= umbralDeIdentificadores else { return nil }
        let lista = Array(ids)
        var movimientos = contexto.leer(
            FetchDescriptor<MovimientoGuardado>(predicate: #Predicate<MovimientoGuardado> { lista.contains($0.id) }))
        var vistos = Set(movimientos.map(\.id))
        var tickets: [TicketGuardado] = []
        for id in ids {
            let buscado: UUID? = id
            let conEllaDePareja = contexto.leer(FetchDescriptor<MovimientoGuardado>(
                predicate: #Predicate<MovimientoGuardado> { $0.transferenciaPar == buscado }))
            for pareja in conEllaDePareja where vistos.insert(pareja.id).inserted { movimientos.append(pareja) }
            tickets += contexto.leer(FetchDescriptor<TicketGuardado>(
                predicate: #Predicate<TicketGuardado> { $0.movimientoID == buscado }))
        }
        return CopiaDeSeguridad(
            cuentas: [], categorias: [], movimientos: movimientos.map(\.nucleo),
            tickets: tickets.map { adjuntoSinContenido($0) })
    }

    /// Un ticket sin su contenido: basta con saber de qué transacción es.
    private static func adjuntoSinContenido(_ ticket: TicketGuardado) -> TicketAdjunto {
        TicketAdjunto(
            id: ticket.id, movimientoID: ticket.movimientoID,
            ticket: Ticket(comercio: "", fecha: nil, total: 0, lineas: []), creadoEn: ticket.creadoEn)
    }

    /// Una transacción recién borrada, con lo que se fue con ella, para poder deshacerlo.
    struct TransaccionBorrada {
        let movimiento: Movimiento
        let tickets: [TicketSuelto]
        /// La pareja del traspaso, que se quedó suelta, y si el traspaso se había apuntado a mano.
        let pareja: UUID?
        let parejaManual: Bool
    }

    /// Borra una transacción guardando lo necesario para deshacerlo. `nil` si no se ha borrado.
    static func borrarParaDeshacer(_ id: UUID, en contexto: ModelContext) -> TransaccionBorrada? {
        guard let guardado = buscar(id, en: contexto) else { return nil }
        let pareja = guardado.transferenciaPar.flatMap { par in buscar(par, en: contexto) }
        let delTicket: UUID? = id
        let tickets = contexto.leer(FetchDescriptor<TicketGuardado>(
            predicate: #Predicate<TicketGuardado> { $0.movimientoID == delTicket }))
        let borrada = TransaccionBorrada(
            movimiento: guardado.nucleo,
            tickets: tickets.map(TicketSuelto.init),
            pareja: pareja?.id,
            parejaManual: pareja?.traspasoManual ?? false)
        let efecto = efecto(de: .movimiento(id), en: contexto)
        guard efecto.sePuede, aplicar(efecto, en: contexto) else { return nil }
        return borrada
    }

    /// Vuelve a poner la transacción con su ticket y vuelve a enlazar su traspaso.
    static func deshacer(_ borrada: TransaccionBorrada, en contexto: ModelContext) {
        contexto.insert(MovimientoGuardado(borrada.movimiento))
        for ticket in borrada.tickets { contexto.insert(TicketGuardado(ticket)) }
        if let pareja = borrada.pareja, let guardada = buscar(pareja, en: contexto) {
            guardada.transferenciaPar = borrada.movimiento.id
            guardada.traspasoManual = borrada.parejaManual
        }
        contexto.guardar()
    }

    /// Una transacción por su identificador, pedida a la base de datos y no buscada entre todas.
    private static func buscar(_ id: UUID, en contexto: ModelContext) -> MovimientoGuardado? {
        let buscado = id
        var busqueda = FetchDescriptor<MovimientoGuardado>(predicate: #Predicate { $0.id == buscado })
        busqueda.fetchLimit = 1
        return contexto.leer(busqueda).first
    }

    /// Lleva un efecto al almacén y guarda. Devuelve si se ha guardado.
    @discardableResult
    static func aplicar(_ efecto: EfectoDeBorrado, en contexto: ModelContext) -> Bool {
        guard efecto.sePuede else { return false }

        let respaldos = Dictionary(
            efecto.vuelvenASuRespaldo.map { ($0.movimientoID, $0) }, uniquingKeysWith: { primero, _ in primero })
        for movimiento in movimientosQueToca(efecto, en: contexto) {
            if efecto.movimientos.contains(movimiento.id) {
                contexto.delete(movimiento)
                continue
            }
            if let respaldo = respaldos[movimiento.id] {
                movimiento.banco = respaldo.banco
            }
            if efecto.dejanDeSerTraspaso.contains(movimiento.id) {
                movimiento.transferenciaPar = nil
                movimiento.traspasoManual = false
            }
            if efecto.movimientosRecategorizados.contains(movimiento.id) {
                movimiento.categoriaID = efecto.nuevaCategoria
            }
        }
        if !efecto.tickets.isEmpty {
            let lista = Array(efecto.tickets)
            let tickets = lista.count <= umbralDeIdentificadores
                ? contexto.leer(FetchDescriptor<TicketGuardado>(
                    predicate: #Predicate<TicketGuardado> { lista.contains($0.id) }))
                : contexto.leer(FetchDescriptor<TicketGuardado>())
            for ticket in tickets where efecto.tickets.contains(ticket.id) {
                contexto.delete(ticket)
            }
        }
        if !efecto.importaciones.isEmpty {
            for lote in contexto.leer(FetchDescriptor<LoteGuardado>()) where efecto.importaciones.contains(lote.id) {
                contexto.delete(lote)
            }
        }
        if !efecto.cuentas.isEmpty {
            for cuenta in contexto.leer(FetchDescriptor<CuentaGuardada>()) where efecto.cuentas.contains(cuenta.id) {
                contexto.delete(cuenta)
            }
        }
        if !efecto.categorias.isEmpty {
            for categoria in contexto.leer(FetchDescriptor<CategoriaGuardada>()) where efecto.categorias.contains(categoria.id) {
                contexto.delete(categoria)
            }
        }
        if !efecto.reglas.isEmpty || !efecto.reglasRecategorizadas.isEmpty {
            for regla in contexto.leer(FetchDescriptor<ReglaGuardada>()) {
                if efecto.reglas.contains(regla.id) {
                    contexto.delete(regla)
                } else if efecto.reglasRecategorizadas.contains(regla.id), let nueva = efecto.nuevaCategoria {
                    regla.categoriaID = nueva
                }
            }
        }
        if !efecto.presupuestos.isEmpty {
            for presupuesto in contexto.leer(FetchDescriptor<PresupuestoGuardado>())
            where efecto.presupuestos.contains(presupuesto.id) {
                contexto.delete(presupuesto)
            }
        }
        if !efecto.activos.isEmpty {
            for activo in contexto.leer(FetchDescriptor<ActivoGuardado>()) where efecto.activos.contains(activo.id) {
                contexto.delete(activo)
            }
            // Con cada activo se van sus precios, que no tienen identificador propio.
            for precio in contexto.leer(FetchDescriptor<PrecioGuardado>()) where efecto.activos.contains(precio.activoID) {
                contexto.delete(precio)
            }
        }
        if !efecto.operaciones.isEmpty || !efecto.operacionesSinPlan.isEmpty {
            for operacion in contexto.leer(FetchDescriptor<OperacionGuardada>()) {
                if efecto.operaciones.contains(operacion.id) {
                    contexto.delete(operacion)
                } else if efecto.operacionesSinPlan.contains(operacion.id) {
                    operacion.planID = nil
                }
            }
        }
        if !efecto.planes.isEmpty {
            for plan in contexto.leer(FetchDescriptor<PlanGuardado>()) where efecto.planes.contains(plan.id) {
                contexto.delete(plan)
            }
        }
        if !efecto.ajustesRecurrentes.isEmpty || !efecto.ajustesRecategorizados.isEmpty
            || !efecto.ajustesSinCategoria.isEmpty || !efecto.ajustesSinCuenta.isEmpty {
            for ajuste in contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>()) {
                if efecto.ajustesRecurrentes.contains(ajuste.id) {
                    contexto.delete(ajuste)
                    continue
                }
                if efecto.ajustesRecategorizados.contains(ajuste.id) { ajuste.categoriaID = efecto.nuevaCategoria }
                if efecto.ajustesSinCategoria.contains(ajuste.id) { ajuste.categoriaID = nil }
                if efecto.ajustesSinCuenta.contains(ajuste.id) { ajuste.cuentaID = nil }
            }
        }
        if !efecto.metas.isEmpty || !efecto.metasSinCuenta.isEmpty {
            for meta in contexto.leer(FetchDescriptor<MetaGuardada>()) {
                if efecto.metas.contains(meta.id) {
                    contexto.delete(meta)
                } else if efecto.metasSinCuenta.contains(meta.id) {
                    meta.cuentaID = nil
                }
            }
        }
        return contexto.guardar()
    }

    /// Las transacciones que un efecto borra o cambia: solo esas, pedidas por su identificador. Si
    /// son demasiadas (`umbralDeIdentificadores`), todas, y el bucle de `aplicar` se queda con
    /// las que le tocan.
    private static func movimientosQueToca(_ efecto: EfectoDeBorrado, en contexto: ModelContext) -> [MovimientoGuardado] {
        let nombrados = efecto.movimientos
            .union(efecto.vuelvenASuRespaldo.map(\.movimientoID))
            .union(efecto.dejanDeSerTraspaso)
            .union(efecto.movimientosRecategorizados)
        guard nombrados.count <= umbralDeIdentificadores else {
            return contexto.leer(FetchDescriptor<MovimientoGuardado>())
        }
        guard !nombrados.isEmpty else { return [] }
        let lista = Array(nombrados)
        return contexto.leer(FetchDescriptor<MovimientoGuardado>(
            predicate: #Predicate<MovimientoGuardado> { lista.contains($0.id) }))
    }

    /// Por qué no se puede borrar, dicho para el usuario.
    static func texto(_ impedimento: ImpedimentoDeBorrado) -> String {
        switch impedimento {
        case .noExiste:
            "Ya no existe."
        case .cuentaConActivos(let cuantos):
            cuantos == 1
                ? "Esta cuenta guarda un activo. Bórralo o pásalo a otra cuenta antes de borrarla."
                : "Esta cuenta guarda \(cuantos) activos. Bórralos o pásalos a otra cuenta antes de borrarla."
        case .categoriaConTransacciones(let cuantas):
            cuantas == 1
                ? "Esta categoría tiene una transacción. Elige a qué categoría pasa antes de borrarla."
                : "Esta categoría tiene \(cuantas) transacciones. Elige a qué categoría pasan antes de borrarla."
        case .categoriaConSubcategorias(let cuantas):
            cuantas == 1
                ? "Esta categoría tiene una subcategoría. Bórrala o muévela antes."
                : "Esta categoría tiene \(cuantas) subcategorías. Bórralas o muévelas antes."
        case .destinoNoValido:
            "Elige otra categoría para sus transacciones."
        case .ventaSinParticipaciones(let descubierta):
            "La venta del \(Formato.fechaCorta(descubierta.venta.fecha)) se quedaría sin participaciones. "
                + "Corrige o borra antes esa venta."
        }
    }

    /// Lo que la regla del núcleo necesita saber. Los tickets van sin su contenido (basta con
    /// saber de qué transacción son) y los precios no hacen falta: se van con su activo.
    static func datos(_ contexto: ModelContext) -> CopiaDeSeguridad {
        CopiaDeSeguridad(
            cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>()).map(\.nucleo),
            categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()).map(\.nucleo),
            movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo),
            reglas: contexto.leer(FetchDescriptor<ReglaGuardada>()).map(\.nucleo),
            tickets: contexto.leer(FetchDescriptor<TicketGuardado>()).map { adjuntoSinContenido($0) },
            presupuestos: contexto.leer(FetchDescriptor<PresupuestoGuardado>()).map(\.nucleo),
            activos: contexto.leer(FetchDescriptor<ActivoGuardado>()).map(\.nucleo),
            operaciones: contexto.leer(FetchDescriptor<OperacionGuardada>()).map(\.nucleo),
            planes: contexto.leer(FetchDescriptor<PlanGuardado>()).map(\.nucleo),
            metas: contexto.leer(FetchDescriptor<MetaGuardada>()).map(\.nucleo),
            lotes: contexto.leer(FetchDescriptor<LoteGuardado>()).map(\.nucleo),
            ajustesRecurrentes: contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>()).map(\.nucleo))
    }
}
