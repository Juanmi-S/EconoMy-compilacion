import Foundation

/// Lo que se puede borrar desde la app.
public enum Borrable: Hashable, Sendable {
    case movimiento(UUID)
    case cuenta(UUID)
    /// Con `pasarA`, sus transacciones y sus reglas pasan a esa otra categoría (TRD: una
    /// categoría con transacciones pide reasignarlas antes de borrarla).
    case categoria(UUID, pasarA: UUID?)
    case activo(UUID)
    case operacion(UUID)
    case plan(UUID)
    // Estos tres no arrastran nada: están aquí para que todo se borre por el mismo sitio.
    case regla(UUID)
    case presupuesto(UUID)
    case meta(UUID)
    /// Deshacer una importación (`LoteDeImportacion`): se van las transacciones que creó y las
    /// que ya estaban dejan de estar respaldadas por sus líneas.
    case importacion(UUID)
    /// Solo el ticket: su transacción se queda, sin el detalle de productos.
    case ticket(UUID)
    /// Lo que el usuario decidió sobre un pago recurrente (`AjusteRecurrente`): al borrarlo,
    /// un pago descartado vuelve a salir, uno corregido vuelve a lo detectado y uno añadido
    /// a mano desaparece.
    case ajusteRecurrente(UUID)
}

/// Un pago que ya estaba y al que una importación le puso una línea del banco como respaldo:
/// al deshacerla vuelve al que tenía antes (casi siempre, ninguno).
public struct RespaldoAnterior: Equatable, Sendable {
    public let movimientoID: UUID
    public let banco: ApunteBancario?

    public init(movimientoID: UUID, banco: ApunteBancario?) {
        self.movimientoID = movimientoID
        self.banco = banco
    }
}

/// Por qué no se puede borrar algo.
public enum ImpedimentoDeBorrado: Equatable, Sendable {
    /// Ya no está.
    case noExiste
    /// La cuenta guarda inversiones: antes hay que borrar sus activos o pasarlos a otra cuenta.
    case cuentaConActivos(Int)
    /// La categoría tiene transacciones y no se ha dicho a cuál pasan.
    case categoriaConTransacciones(Int)
    /// La categoría tiene subcategorías: antes hay que borrarlas o moverlas.
    case categoriaConSubcategorias(Int)
    /// La categoría a la que pasarían las transacciones no existe o es la misma que se borra.
    case destinoNoValido
    /// Borrar la compra dejaría una venta posterior sin participaciones.
    case ventaSinParticipaciones(VentaDescubierta)
}

/// Todo lo que pasa al borrar algo: qué más se borra con ello y qué cambia en lo que se queda.
/// Con `impedimento` no se borra nada.
public struct EfectoDeBorrado: Equatable, Sendable {
    public var impedimento: ImpedimentoDeBorrado?

    // Se borran.
    public var cuentas: Set<UUID> = []
    public var categorias: Set<UUID> = []
    public var movimientos: Set<UUID> = []
    public var tickets: Set<UUID> = []
    public var reglas: Set<UUID> = []
    public var presupuestos: Set<UUID> = []
    /// Con cada activo se van también sus precios, que no tienen identificador propio.
    public var activos: Set<UUID> = []
    public var operaciones: Set<UUID> = []
    public var planes: Set<UUID> = []
    public var metas: Set<UUID> = []
    /// Importaciones (`LoteDeImportacion`) que dejan de estar en la lista.
    public var importaciones: Set<UUID> = []
    public var ajustesRecurrentes: Set<UUID> = []

    // Se quedan, pero cambian.
    /// Pagos que ya estaban antes de una importación y vuelven al respaldo del banco que
    /// tenían. Solo eso: lo que el usuario les haya cambiado después se queda.
    public var vuelvenASuRespaldo: [RespaldoAnterior] = []
    /// Movimientos que dejan de ser un traspaso porque se borra su pareja: vuelven a contar
    /// como un gasto o un ingreso normal.
    public var dejanDeSerTraspaso: Set<UUID> = []
    /// Metas que se quedan sin cuenta.
    public var metasSinCuenta: Set<UUID> = []
    /// Compras ya confirmadas que dejan de estar ligadas a un plan.
    public var operacionesSinPlan: Set<UUID> = []
    /// Transacciones y reglas que pasan a `nuevaCategoria`.
    public var movimientosRecategorizados: Set<UUID> = []
    public var reglasRecategorizadas: Set<UUID> = []
    public var nuevaCategoria: UUID?
    /// Ajustes de pagos recurrentes que pasan a `nuevaCategoria`, o que se quedan sin la
    /// categoría o sin la cuenta que el usuario les puso (vuelve a valer la detectada).
    public var ajustesRecategorizados: Set<UUID> = []
    public var ajustesSinCategoria: Set<UUID> = []
    public var ajustesSinCuenta: Set<UUID> = []

    public init(impedimento: ImpedimentoDeBorrado? = nil) {
        self.impedimento = impedimento
    }

    public var sePuede: Bool { impedimento == nil }
}

/// Una referencia a algo que ya no existe.
public enum Huerfano: Hashable, Sendable {
    case movimientoSinCuenta(UUID)
    case movimientoSinCategoria(UUID)
    /// Un traspaso cuya pareja no existe o no le corresponde.
    case traspasoSinPareja(UUID)
    case ticketSinMovimiento(UUID)
    case reglaSinCategoria(UUID)
    case presupuestoSinCategoria(UUID)
    case subcategoriaSinPadre(UUID)
    case activoSinCuenta(UUID)
    case operacionSinActivo(UUID)
    case operacionSinPlan(UUID)
    /// Precios de un activo que no existe (el identificador es el del activo).
    case preciosSinActivo(UUID)
    case planSinActivo(UUID)
    case metaSinCuenta(UUID)
    case importacionSinCuenta(UUID)
    case ajusteSinCategoria(UUID)
    case ajusteSinCuenta(UUID)
}

/// La regla única de «qué arrastra un borrado». La app pregunta aquí antes de borrar y aplica
/// el efecto entero, para que nunca quede un dato apuntando a otro que ya no existe: un ticket
/// sin su transacción (que seguiría contando en Estadísticas), media pareja de un traspaso
/// (que se quedaría fuera de los totales para siempre), una regla o un presupuesto de una
/// categoría borrada, o los activos de una cuenta eliminada.
public enum Borrados {

    public static func efecto(de borrable: Borrable, en datos: CopiaDeSeguridad) -> EfectoDeBorrado {
        switch borrable {
        case let .movimiento(id):
            guard datos.movimientos.contains(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            return efecto(deLosMovimientos: [id], en: datos)

        case let .cuenta(id):
            guard datos.cuentas.contains(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            let activos = datos.activos.filter { $0.cuentaID == id }.count
            guard activos == 0 else { return EfectoDeBorrado(impedimento: .cuentaConActivos(activos)) }
            var efecto = efecto(
                deLosMovimientos: Set(datos.movimientos.filter { $0.cuentaID == id }.map(\.id)), en: datos)
            efecto.cuentas = [id]
            efecto.metasSinCuenta = Set(datos.metas.filter { $0.cuentaID == id }.map(\.id))
            // Sus importaciones ya no tienen nada que deshacer.
            efecto.importaciones = Set(datos.lotes.filter { $0.cuentaID == id }.map(\.id))
            efecto.ajustesSinCuenta = Set(datos.ajustesRecurrentes.filter { $0.cuentaID == id }.map(\.id))
            return efecto

        case let .categoria(id, pasarA):
            guard datos.categorias.contains(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            let hijas = datos.categorias.filter { $0.padreID == id }.count
            guard hijas == 0 else { return EfectoDeBorrado(impedimento: .categoriaConSubcategorias(hijas)) }
            let suyos = Set(datos.movimientos.filter { $0.categoriaID == id }.map(\.id))
            let susReglas = Set(datos.reglas.filter { $0.categoriaID == id }.map(\.id))
            let susAjustes = Set(datos.ajustesRecurrentes.filter { $0.categoriaID == id }.map(\.id))
            var efecto = EfectoDeBorrado()
            if let pasarA {
                guard pasarA != id, datos.categorias.contains(where: { $0.id == pasarA }) else {
                    return EfectoDeBorrado(impedimento: .destinoNoValido)
                }
                efecto.nuevaCategoria = pasarA
                efecto.movimientosRecategorizados = suyos
                efecto.reglasRecategorizadas = susReglas
                efecto.ajustesRecategorizados = susAjustes
            } else {
                guard suyos.isEmpty else { return EfectoDeBorrado(impedimento: .categoriaConTransacciones(suyos.count)) }
                efecto.reglas = susReglas
                efecto.ajustesSinCategoria = susAjustes
            }
            efecto.categorias = [id]
            efecto.presupuestos = Set(datos.presupuestos.filter { $0.categoriaID == id }.map(\.id))
            return efecto

        case let .activo(id):
            guard datos.activos.contains(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            var efecto = EfectoDeBorrado()
            efecto.activos = [id]
            efecto.operaciones = Set(datos.operaciones.filter { $0.activoID == id }.map(\.id))
            efecto.planes = Set(datos.planes.filter { $0.activoID == id }.map(\.id))
            return efecto

        case let .operacion(id):
            guard let operacion = datos.operaciones.first(where: { $0.id == id }) else {
                return EfectoDeBorrado(impedimento: .noExiste)
            }
            if let descubierta = Cartera.ventaDescubierta(alBorrar: [id], de: operacion.activoID, en: datos.operaciones) {
                return EfectoDeBorrado(impedimento: .ventaSinParticipaciones(descubierta))
            }
            var efecto = EfectoDeBorrado()
            efecto.operaciones = [id]
            return efecto

        case let .plan(id):
            guard datos.planes.contains(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            var efecto = EfectoDeBorrado()
            efecto.planes = [id]
            // Las compras por confirmar eran solo un recordatorio del plan; las confirmadas son
            // compras de verdad y se quedan.
            for operacion in datos.operaciones where operacion.planID == id {
                if operacion.estado == .pendiente {
                    efecto.operaciones.insert(operacion.id)
                } else {
                    efecto.operacionesSinPlan.insert(operacion.id)
                }
            }
            return efecto

        case let .regla(id):
            guard datos.reglas.contains(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            var efecto = EfectoDeBorrado()
            efecto.reglas = [id]
            return efecto

        case let .presupuesto(id):
            guard datos.presupuestos.contains(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            var efecto = EfectoDeBorrado()
            efecto.presupuestos = [id]
            return efecto

        case let .meta(id):
            guard datos.metas.contains(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            var efecto = EfectoDeBorrado()
            efecto.metas = [id]
            return efecto

        case let .ajusteRecurrente(id):
            guard datos.ajustesRecurrentes.contains(where: { $0.id == id }) else {
                return EfectoDeBorrado(impedimento: .noExiste)
            }
            var efecto = EfectoDeBorrado()
            efecto.ajustesRecurrentes = [id]
            return efecto

        case let .ticket(id):
            guard datos.tickets.contains(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            var efecto = EfectoDeBorrado()
            efecto.tickets = [id]
            return efecto

        case let .importacion(id):
            guard let lote = datos.lotes.first(where: { $0.id == id }) else { return EfectoDeBorrado(impedimento: .noExiste) }
            // Lo que creó se borra como cualquier transacción: con su ticket, y soltando a la
            // pareja de un traspaso que se quede.
            let creadas = Set(datos.movimientos.filter { $0.lote == id }.map(\.id))
            var efecto = efecto(deLosMovimientos: creadas, en: datos)
            efecto.importaciones = [id]
            // Lo que ya estaba vuelve al respaldo que tenía. Si ya no existe, no hay nada que devolver.
            let actuales = Dictionary(datos.movimientos.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
            for anterior in lote.anteriores where !creadas.contains(anterior.id) {
                guard let actual = actuales[anterior.id], actual.banco != anterior.banco else { continue }
                efecto.vuelvenASuRespaldo.append(RespaldoAnterior(movimientoID: anterior.id, banco: anterior.banco))
            }
            return efecto
        }
    }

    /// Cuántas transacciones de las que creó una importación siguen existiendo.
    public static func creadasQueQuedan(de lote: UUID, en movimientos: [Movimiento]) -> Int {
        movimientos.filter { $0.lote == lote }.count
    }

    /// Borrar varias transacciones a la vez (deshacer una importación, vaciar una cuenta): con
    /// cada una se va su ticket, y su pareja de traspaso, si se queda, deja de serlo.
    public static func efecto(deLosMovimientos ids: Set<UUID>, en datos: CopiaDeSeguridad) -> EfectoDeBorrado {
        var efecto = EfectoDeBorrado()
        efecto.movimientos = ids
        efecto.tickets = Set(datos.tickets.filter { ticket in ticket.movimientoID.map(ids.contains) ?? false }.map(\.id))
        for movimiento in datos.movimientos where !ids.contains(movimiento.id) {
            if let par = movimiento.transferenciaPar, ids.contains(par) {
                efecto.dejanDeSerTraspaso.insert(movimiento.id)
            }
        }
        return efecto
    }

    /// Los datos después del borrado. Con un impedimento, los mismos.
    public static func aplicar(_ efecto: EfectoDeBorrado, a datos: CopiaDeSeguridad) -> CopiaDeSeguridad {
        guard efecto.sePuede else { return datos }
        var resultado = datos
        resultado.cuentas.removeAll { efecto.cuentas.contains($0.id) }
        resultado.categorias.removeAll { efecto.categorias.contains($0.id) }
        resultado.tickets.removeAll { efecto.tickets.contains($0.id) }
        resultado.presupuestos.removeAll { efecto.presupuestos.contains($0.id) }
        resultado.activos.removeAll { efecto.activos.contains($0.id) }
        resultado.precios.removeAll { efecto.activos.contains($0.activoID) }
        resultado.planes.removeAll { efecto.planes.contains($0.id) }

        resultado.lotes.removeAll { efecto.importaciones.contains($0.id) }
        resultado.ajustesRecurrentes.removeAll { efecto.ajustesRecurrentes.contains($0.id) }
        resultado.ajustesRecurrentes = resultado.ajustesRecurrentes.map { ajuste in
            var cambiado = ajuste
            if efecto.ajustesRecategorizados.contains(ajuste.id) { cambiado.categoriaID = efecto.nuevaCategoria }
            if efecto.ajustesSinCategoria.contains(ajuste.id) { cambiado.categoriaID = nil }
            if efecto.ajustesSinCuenta.contains(ajuste.id) { cambiado.cuentaID = nil }
            return cambiado
        }

        let respaldos = Dictionary(
            efecto.vuelvenASuRespaldo.map { ($0.movimientoID, $0) }, uniquingKeysWith: { primero, _ in primero })
        resultado.movimientos.removeAll { efecto.movimientos.contains($0.id) }
        resultado.movimientos = resultado.movimientos.map { movimiento in
            var cambiado = movimiento
            if let respaldo = respaldos[movimiento.id] { cambiado.banco = respaldo.banco }
            if efecto.dejanDeSerTraspaso.contains(movimiento.id) {
                cambiado.transferenciaPar = nil
                cambiado.traspasoManual = false
            }
            if efecto.movimientosRecategorizados.contains(movimiento.id) { cambiado.categoriaID = efecto.nuevaCategoria }
            return cambiado
        }
        resultado.reglas.removeAll { efecto.reglas.contains($0.id) }
        if let nueva = efecto.nuevaCategoria {
            resultado.reglas = resultado.reglas.map { regla in
                var cambiada = regla
                if efecto.reglasRecategorizadas.contains(regla.id) { cambiada.categoriaID = nueva }
                return cambiada
            }
        }
        resultado.operaciones.removeAll { efecto.operaciones.contains($0.id) }
        resultado.operaciones = resultado.operaciones.map { operacion in
            var cambiada = operacion
            if efecto.operacionesSinPlan.contains(operacion.id) { cambiada.planID = nil }
            return cambiada
        }
        resultado.metas.removeAll { efecto.metas.contains($0.id) }
        resultado.metas = resultado.metas.map { meta in
            var cambiada = meta
            if efecto.metasSinCuenta.contains(meta.id) { cambiada.cuentaID = nil }
            return cambiada
        }
        return resultado
    }

    /// Las referencias a cosas que no existen. Después de cualquier borrado tiene que seguir
    /// vacío: es lo que comprueban las pruebas, y sirve para revisar una copia antes de restaurarla.
    public static func huerfanos(en datos: CopiaDeSeguridad) -> Set<Huerfano> {
        let cuentas = Set(datos.cuentas.map(\.id))
        let categorias = Set(datos.categorias.map(\.id))
        let activos = Set(datos.activos.map(\.id))
        let planes = Set(datos.planes.map(\.id))
        let movimientos = Dictionary(datos.movimientos.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })

        var huerfanos: Set<Huerfano> = []
        for movimiento in datos.movimientos {
            if let cuenta = movimiento.cuentaID, !cuentas.contains(cuenta) { huerfanos.insert(.movimientoSinCuenta(movimiento.id)) }
            if let categoria = movimiento.categoriaID, !categorias.contains(categoria) {
                huerfanos.insert(.movimientoSinCategoria(movimiento.id))
            }
            if let par = movimiento.transferenciaPar, movimientos[par]?.transferenciaPar != movimiento.id {
                huerfanos.insert(.traspasoSinPareja(movimiento.id))
            }
        }
        for ticket in datos.tickets {
            if let movimiento = ticket.movimientoID, movimientos[movimiento] == nil { huerfanos.insert(.ticketSinMovimiento(ticket.id)) }
        }
        for regla in datos.reglas where !categorias.contains(regla.categoriaID) { huerfanos.insert(.reglaSinCategoria(regla.id)) }
        for presupuesto in datos.presupuestos where !categorias.contains(presupuesto.categoriaID) {
            huerfanos.insert(.presupuestoSinCategoria(presupuesto.id))
        }
        for categoria in datos.categorias {
            if let padre = categoria.padreID, !categorias.contains(padre) { huerfanos.insert(.subcategoriaSinPadre(categoria.id)) }
        }
        for activo in datos.activos {
            if let cuenta = activo.cuentaID, !cuentas.contains(cuenta) { huerfanos.insert(.activoSinCuenta(activo.id)) }
        }
        for operacion in datos.operaciones {
            if !activos.contains(operacion.activoID) { huerfanos.insert(.operacionSinActivo(operacion.id)) }
            if let plan = operacion.planID, !planes.contains(plan) { huerfanos.insert(.operacionSinPlan(operacion.id)) }
        }
        for precio in datos.precios where !activos.contains(precio.activoID) { huerfanos.insert(.preciosSinActivo(precio.activoID)) }
        for plan in datos.planes where !activos.contains(plan.activoID) { huerfanos.insert(.planSinActivo(plan.id)) }
        for meta in datos.metas {
            if let cuenta = meta.cuentaID, !cuentas.contains(cuenta) { huerfanos.insert(.metaSinCuenta(meta.id)) }
        }
        for lote in datos.lotes {
            if let cuenta = lote.cuentaID, !cuentas.contains(cuenta) { huerfanos.insert(.importacionSinCuenta(lote.id)) }
        }
        for ajuste in datos.ajustesRecurrentes {
            if let categoria = ajuste.categoriaID, !categorias.contains(categoria) { huerfanos.insert(.ajusteSinCategoria(ajuste.id)) }
            if let cuenta = ajuste.cuentaID, !cuentas.contains(cuenta) { huerfanos.insert(.ajusteSinCuenta(ajuste.id)) }
        }
        return huerfanos
    }
}
