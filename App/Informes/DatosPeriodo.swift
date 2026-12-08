import EconoMyCore
import Foundation

/// Todo lo que enseña Estadísticas para un periodo: solo lo personal (las cuentas compartidas
/// tienen su pantalla) y lo que dicen los tickets de la compra.
struct DatosPeriodo {
    let tipo: TipoPeriodo
    let rango: RangoDeMeses
    let informes: DatosInformes
    /// Nombre de cada categoría, para los textos de «Más detalle».
    let nombresDeCategoria: [UUID: String]
    let tickets: [Ticket]
    let porTipo: [GastoPorTipo]
    let productos: [ResumenProducto]

    var totalCompras: Decimal { porTipo.reduce(Decimal(0)) { $0 + $1.gasto } }

    init(
        tipo: TipoPeriodo, desplazamiento: Int, hoy: Date,
        cuentas: [Cuenta], movimientos: [Movimiento], categorias: [Categoria],
        tickets: [(movimientoID: UUID?, ticket: Ticket)]
    ) {
        self.tipo = tipo
        rango = tipo.rango(desplazamiento: desplazamiento, hoy: hoy)
        let personales = CuentasCompartidas.personales(cuentas: cuentas, movimientos: movimientos).movimientos
        informes = DatosInformes(rango: rango, tipo: tipo, hoy: hoy, movimientos: personales, categorias: categorias)
        nombresDeCategoria = Dictionary(categorias.map { ($0.id, $0.nombre) }, uniquingKeysWith: { primero, _ in primero })

        // Tickets del periodo que no son de una cuenta compartida.
        let idsPersonales = Set(personales.map(\.id))
        let limites = rango.limites()
        self.tickets = tickets
            .filter { $0.movimientoID.map { idsPersonales.contains($0) } ?? true }
            .map { $0.ticket }
            .filter {
                guard let fecha = $0.fecha else { return false }
                return fecha >= limites.desde && fecha < limites.hasta
            }
        porTipo = AnalisisDeProductos.gastoPorTipo(de: self.tickets)
        productos = AnalisisDeProductos.productos(de: self.tickets)
    }
}

extension DatosPeriodo {
    /// Los datos del periodo, recalculados solo si ha cambiado algo de lo que dependen.
    @MainActor
    static func de(
        tipo: TipoPeriodo, desplazamiento: Int,
        cuentas: [CuentaGuardada], movimientos: [MovimientoGuardado], categorias: [CategoriaGuardada],
        tickets: [TicketGuardado], hoy: Date = .now, memoria: Memoria<DatosPeriodo>
    ) -> DatosPeriodo {
        let nucleo = (cuentas: cuentas.map(\.nucleo), movimientos: movimientos.map(\.nucleo), categorias: categorias.map(\.nucleo))
        let firma = Firma.de(
            tipo, desplazamiento, Calendar.madrid.startOfDay(for: hoy), nucleo.cuentas, nucleo.movimientos, nucleo.categorias,
            tickets.map { [$0.id, $0.movimientoID] })
        return memoria.valor(firma: firma) {
            DatosPeriodo(
                tipo: tipo, desplazamiento: desplazamiento, hoy: hoy,
                cuentas: nucleo.cuentas, movimientos: nucleo.movimientos, categorias: nucleo.categorias,
                tickets: tickets.compactMap { guardado in
                    guardado.ticket.map { (movimientoID: guardado.movimientoID, ticket: $0) }
                })
        }
    }
}
