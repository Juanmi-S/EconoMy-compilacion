import EconoMyCore
import Foundation

/// Las cifras de Estadísticas de un periodo, a partir de los tipos del núcleo.
struct DatosInformes {
    let resumen: ResumenPeriodo
    let resumenAnterior: ResumenPeriodo
    let enCurso: Bool
    private let rango: RangoDeMeses
    let porCategoria: [GastoCategoria]
    let evolucion: [ResumenMes]
    /// Lo que hace falta para decidir qué meses valen en una media o en una variación
    /// (`MediasDeInformes`): hoy y el primer movimiento de todos los datos.
    private let hoy: Date
    private let primerDato: Date?
    let ritmo: Ritmo?
    let reparto: RepartoPorGrupos
    let comercios: [GastoComercio]

    struct Ritmo {
        let actual: [PuntoAcumulado]
        let anterior: [PuntoAcumulado]
        let diasDelMes: Int
        /// «Llevas 420,00 € hasta el día 12. En octubre, a esas alturas: 380,00 €.»
        let resumen: String
        /// «Llevas 420,00 €; en octubre, 380,00 €»: para la fila de «Más detalle».
        let corto: String
    }

    init(rango: RangoDeMeses, tipo: TipoPeriodo, hoy: Date, movimientos: [Movimiento], categorias: [Categoria]) {
        let mesActual = Mes(contiene: hoy)
        let primerDato = movimientos.map(\.fecha).min()
        self.hoy = hoy
        self.primerDato = primerDato
        self.rango = rango
        resumen = Informes.resumen(de: rango, movimientos: movimientos, categorias: categorias)
        resumenAnterior = Informes.resumen(de: rango.anterior, movimientos: movimientos, categorias: categorias)
        enCurso = rango.fin >= mesActual
        porCategoria = Informes.gastosPorCategoria(en: rango, movimientos: movimientos, categorias: categorias)
        reparto = Informes.reparto(en: rango, movimientos: movimientos, categorias: categorias)
        comercios = Informes.principalesComercios(en: rango, movimientos: movimientos, categorias: categorias)

        // Evolución: seis meses hasta el final del periodo (mes o trimestre) o el periodo entero,
        // sin meses futuros ni anteriores al primer movimiento.
        let finGrafico = min(rango.fin, mesActual)
        var meses = (tipo == .mes || tipo == .trimestre)
            ? RangoDeMeses(inicio: finGrafico.desplazado(-5), fin: finGrafico).meses
            : rango.meses.filter { $0 <= mesActual }
        if let primero = primerDato.map({ Mes(contiene: $0) }) {
            let recortados = meses.filter { $0 >= primero }
            if !recortados.isEmpty { meses = recortados }
        }
        evolucion = meses.map { CalculadoraDelMes.resumen(de: $0, movimientos: movimientos, categorias: categorias) }

        if tipo == .mes {
            let mes = rango.inicio
            let actual = Informes.gastoAcumulado(en: mes, movimientos: movimientos, categorias: categorias, hasta: hoy)
            let anterior = Informes.gastoAcumulado(en: mes.anterior, movimientos: movimientos, categorias: categorias)
            let dias = Calendar.madrid.range(of: .day, in: .month, for: mes.inicio())?.count ?? 30
            var texto = "Sin gastos este mes."
            var corto = "Sin gastos este mes"
            if let ultimo = actual.last {
                let llevas = mes == mesActual ? "Llevas" : "Gastaste"
                texto = "\(llevas) \(Formato.dinero(ultimo.acumulado)) hasta el día \(ultimo.dia)."
                corto = "\(llevas) \(Formato.dinero(ultimo.acumulado))"
                if let comparable = anterior.first(where: { $0.dia == ultimo.dia }) ?? anterior.last {
                    texto += " En \(Formato.nombreMes(mes.anterior)), a esas alturas: \(Formato.dinero(comparable.acumulado))."
                    corto += "; en \(Formato.nombreMes(mes.anterior)), \(Formato.dinero(comparable.acumulado))"
                }
            }
            ritmo = Ritmo(actual: actual, anterior: anterior, diasDelMes: dias, resumen: texto, corto: corto)
        } else {
            ritmo = nil
        }
    }

    /// "Un 12 % más que el periodo anterior", "Un 1 % menos…" o "Igual que el periodo anterior", solo
    /// con periodos cerrados y un anterior con datos. Tampoco si uno de los dos incluye un mes a
    /// medias (datos desde el día 6 o después): saldría «un 329 % más».
    func cambio(_ campo: KeyPath<ResumenPeriodo, Decimal>) -> String? {
        guard !enCurso,
              MediasDeInformes.variacionComparable(rango: rango, hoy: hoy, primerDato: primerDato)
        else { return nil }
        let antes = resumenAnterior[keyPath: campo]
        guard antes > 0 else { return nil }
        let variacion = (resumen[keyPath: campo] - antes) / antes
        let cuanto = Formato.porcentaje(abs(variacion))
        // Si redondeado a entero es 0 %, no hay más ni menos.
        if cuanto == Formato.porcentaje(0) { return "Igual que el periodo anterior" }
        return variacion > 0
            ? "Un \(cuanto) más que el periodo anterior"
            : "Un \(cuanto) menos que el periodo anterior"
    }

    /// La media mensual de los meses cerrados y enteros, o `nil` si aún no hay ninguno.
    func mediaMensual(_ campo: KeyPath<ResumenMes, Decimal>) -> Decimal? {
        MediasDeInformes.media(campo, de: evolucion, hoy: hoy, primerDato: primerDato)
    }
}
