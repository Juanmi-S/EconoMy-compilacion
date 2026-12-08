import Foundation

// Dos respuestas que antes no existían y se contestaban con otra cosa: lo que te han devuelto
// (se respondía que Emy no aconseja sobre inversiones, por «reembolsado») y lo que la pregunta
// nombra sin ser una categoría ni un comercio tuyo (se respondía con el gasto total).

extension Contexto {

    /// Las devoluciones de un periodo: importes a favor en categorías de gasto. Ya restan del
    /// gasto en todas las demás cifras; aquí se cuentan aparte.
    func devoluciones(_ consulta: Consulta) -> RespuestaEmy {
        let categoria = buscarCategoria(consulta.categoria)
        let sujeto = Sujeto(categoria: categoria, comercio: categoria == nil ? consulta.comercio : nil)
        let respondida = Consulta(
            tipo: .devoluciones, periodo: consulta.periodo, categoria: sujeto.categoria?.nombre, comercio: sujeto.comercio)
        var periodo = consulta.periodo.periodo(hoy: hoy, calendario: calendario)
        if periodo.esMedia {
            // De una media, los meses de los que sale.
            let primero = Mes(contiene: periodo.desde, calendario: calendario)
            periodo = reloj.meses(primero, primero.desplazado(periodo.mesesDeMedia - 1))
        }
        if let aviso = sinDatos(periodo) { return RespuestaEmy(texto: aviso, consulta: respondida, pose: .encoge) }

        let deGasto = categoriasDeGasto
        let hijas = Set(datos.categorias.filter { categoria != nil && $0.padreID == categoria?.id }.map(\.id))
        let comercioPlegado = sujeto.comercio.map(Texto.plegado)
        var total = Decimal(0)
        var cuantas = 0
        for movimiento in movimientos(desde: periodo.desde, hasta: periodo.hasta) {
            if let categoria {
                guard let id = movimiento.categoriaID, id == categoria.id || hijas.contains(id) else { continue }
            } else if let comercioPlegado {
                guard plegado(movimiento.comercio) == comercioPlegado
                        || plegado(movimiento.conceptoOriginal) == comercioPlegado else { continue }
            }
            guard let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto), aporte < 0 else { continue }
            total -= aporte
            cuantas += 1
        }

        let donde = sujeto.nombre.map { " en \($0)" } ?? ""
        guard cuantas > 0 else {
            return RespuestaEmy(
                texto: "\(mayuscula(periodo.nombre)) no tienes devoluciones\(donde).", fuente: fuente(periodo), consulta: respondida)
        }
        let veces = cuantas == 1 ? "1 devolución" : "\(cuantas) devoluciones"
        return RespuestaEmy(
            texto: "\(mayuscula(periodo.nombre)) te devolvieron **\(dinero(total))**\(donde) en \(veces). Ya está descontado de lo que gastaste.",
            fuente: fuente(periodo), consulta: respondida)
    }

    /// La pregunta nombra algo («zapatos», «Tagliatella», «Amazon») que no es el nombre entero
    /// de ninguna categoría ni comercio. Si está dentro de un solo nombre, es ese; si está en
    /// varios, pregunta cuál; si no está en ninguno, lo dice.
    func sinEncontrar(_ consulta: Consulta, _ desconocido: String) -> RespuestaEmy {
        let buscado = " " + plegado(desconocido) + " "
        func loLleva(_ nombre: String) -> Bool { (" " + plegado(nombre) + " ").contains(buscado) }

        let categorias = datos.categorias.filter { !$0.oculta && loLleva($0.nombre) }.map(\.nombre)
        // Los comercios, del más reciente al más antiguo.
        var comercios: [String] = []
        var vistos: Set<String> = []
        for movimiento in ordenados.reversed() where !movimiento.comercio.isEmpty {
            guard vistos.insert(movimiento.comercio).inserted, loLleva(movimiento.comercio),
                  !comercios.contains(where: { plegado($0) == plegado(movimiento.comercio) }) else { continue }
            comercios.append(movimiento.comercio)
        }

        let nombres = categorias + comercios
        if nombres.count == 1 {
            var resuelta = consulta
            resuelta.desconocido = nil
            resuelta.categoria = categorias.first
            resuelta.comercio = categorias.isEmpty ? comercios.first : nil
            return gasto(resuelta)
        }
        guard !nombres.isEmpty else {
            return RespuestaEmy(
                texto: "No encuentro ninguna categoría ni comercio que se llame «\(desconocido)». Dímelo con el nombre que tiene en tus transacciones.",
                sugerencias: ["¿En qué gasto más?"], consulta: consulta, pose: .encoge)
        }
        let primeros = Array(nombres.prefix(3))
        let resto = nombres.count - primeros.count
        let enumerados = resto > 0 ? primeros.joined(separator: ", ") + " y \(resto) más" : lista(primeros)
        return RespuestaEmy(
            texto: "Con «\(desconocido)» encuentro varios: \(enumerados). ¿Cuál quieres mirar?",
            sugerencias: primeros.map { "¿Cuánto gasté en \($0)?" }, consulta: consulta, pose: .piensa)
    }
}
