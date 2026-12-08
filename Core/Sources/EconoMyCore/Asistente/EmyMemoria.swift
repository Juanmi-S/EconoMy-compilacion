import Foundation

/// Lo que Emy calcula una sola vez por respuesta. Con 20.000 transacciones, recorrerlas todas
/// (y limpiar el nombre de cada comercio) en cada suma hacía tardar varios segundos a «¿En qué
/// puedo ahorrar?» y al resumen del mes.
final class MemoriaDeContexto {
    /// Los movimientos por fecha, con sus fechas aparte para buscar un tramo.
    var ordenados: [Movimiento]?
    var fechas: [Date] = []
    var porID: [UUID: Movimiento]?
    var categoriasDeGasto: Clasificador.ClasesDeCategoria?
    var recurrentes: [Date: [Recurrente]] = [:]
    var agrupados: DetectorDeRecurrentes.Agrupados?
    var plegados: [String: String] = [:]
    var nombres: [String: (nombre: String, plegado: String)] = [:]
}

extension Contexto {

    /// Todos los movimientos, del más antiguo al más reciente.
    var ordenados: [Movimiento] {
        if let ordenados = memoria.ordenados { return ordenados }
        let ordenados = datos.movimientos.sorted { $0.fecha < $1.fecha }
        memoria.ordenados = ordenados
        memoria.fechas = ordenados.map(\.fecha)
        return ordenados
    }

    /// Los movimientos con fecha en `desde ..< hasta`, por fecha, sin recorrer los demás.
    func movimientos(desde: Date, hasta: Date) -> ArraySlice<Movimiento> {
        let todos = ordenados
        let inicio = posicion(delPrimeroDesde: desde)
        let fin = posicion(delPrimeroDesde: hasta)
        return inicio < fin ? todos[inicio..<fin] : []
    }

    /// La posición del primer movimiento con fecha igual o posterior a `fecha`.
    private func posicion(delPrimeroDesde fecha: Date) -> Int {
        let fechas = memoria.fechas
        var bajo = 0
        var alto = fechas.count
        while bajo < alto {
            let medio = (bajo + alto) / 2
            if fechas[medio] < fecha { bajo = medio + 1 } else { alto = medio }
        }
        return bajo
    }

    func movimiento(conID id: UUID) -> Movimiento? {
        if let porID = memoria.porID { return porID[id] }
        let porID = Dictionary(datos.movimientos.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
        memoria.porID = porID
        return porID[id]
    }

    var categoriasDeGasto: Clasificador.ClasesDeCategoria {
        if let conjunto = memoria.categoriasDeGasto { return conjunto }
        let conjunto = Clasificador.categoriasDeGasto(datos.categorias)
        memoria.categoriasDeGasto = conjunto
        return conjunto
    }

    /// Los pagos recurrentes tal como se veían ese día, sin los que el usuario descartó, con lo
    /// que corrigió y con los que añadió a mano.
    func recurrentes(al fecha: Date) -> [Recurrente] {
        if let guardados = memoria.recurrentes[fecha] { return guardados }
        let agrupados = memoria.agrupados ?? DetectorDeRecurrentes.agrupar(datos.movimientos, calendario: calendario)
        memoria.agrupados = agrupados
        let detectados = DetectorDeRecurrentes.detectar(en: agrupados, hoy: fecha, calendario: calendario)
        let ajustados = AjustesRecurrentes.aplicar(datos.ajustesRecurrentes, a: detectados, hoy: fecha, calendario: calendario)
        memoria.recurrentes[fecha] = ajustados
        return ajustados
    }

    /// `Texto.plegado`, sin repetir el trabajo para el mismo texto.
    func plegado(_ texto: String) -> String {
        if let guardado = memoria.plegados[texto] { return guardado }
        let resultado = Texto.plegado(texto)
        memoria.plegados[texto] = resultado
        return resultado
    }

    /// El nombre del comercio de un movimiento (el suyo o, si no tiene, su concepto limpio) y
    /// ese nombre plegado, para agrupar.
    func nombreDelComercio(_ movimiento: Movimiento) -> (nombre: String, plegado: String) {
        let crudo = movimiento.comercio.isEmpty ? movimiento.conceptoOriginal : movimiento.comercio
        if let guardado = memoria.nombres[crudo] { return guardado }
        let nombre = movimiento.comercio.isEmpty ? NormalizadorDeComercios.limpiar(crudo) : crudo
        let resultado = (nombre, Texto.plegado(nombre))
        memoria.nombres[crudo] = resultado
        return resultado
    }
}
