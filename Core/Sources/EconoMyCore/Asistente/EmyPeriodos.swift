import Foundation

// Las cuentas de Emy con fechas exactas: cualquier periodo, una categoría o un comercio, y las
// respuestas de gasto, ingresos y ahorro para los periodos que no son un mes o este año.

extension Contexto {

    /// Una categoría (con sus subcategorías) o un comercio. Sin ninguno de los dos, todo.
    struct Sujeto: Equatable {
        var categoria: Categoria?
        var comercio: String?

        var nombre: String? { categoria?.nombre ?? comercio }
        var esTodo: Bool { categoria == nil && comercio == nil }
    }

    /// Lo que suman los movimientos de un sujeto en un periodo. En una media, lo de un mes medio.
    struct Suma {
        var gasto = Decimal(0)
        var ingresos = Decimal(0)
        var pagos = 0
        var porCategoria: [UUID?: Decimal] = [:]
        /// Por comercio plegado: el nombre para mostrar y el gasto.
        var porComercio: [String: (nombre: String, total: Decimal)] = [:]

        var ahorro: Decimal { ingresos - gasto }

        mutating func añadir(_ otra: Suma) {
            gasto += otra.gasto
            ingresos += otra.ingresos
            pagos += otra.pagos
            for (clave, valor) in otra.porCategoria { porCategoria[clave, default: 0] += valor }
            for (clave, valor) in otra.porComercio {
                porComercio[clave, default: (valor.nombre, 0)].total += valor.total
            }
        }

        /// Dividida entre `n` meses y redondeada al céntimo (los pagos, a la unidad).
        func dividida(entre n: Int) -> Suma {
            guard n > 1 else { return self }
            let divisor = Decimal(n)
            var resultado = Suma()
            resultado.gasto = Dinero.redondear(gasto / divisor)
            resultado.ingresos = Dinero.redondear(ingresos / divisor)
            resultado.pagos = Int((Double(pagos) / Double(n)).rounded())
            resultado.porCategoria = porCategoria.mapValues { Dinero.redondear($0 / divisor) }
            resultado.porComercio = porComercio.mapValues { ($0.nombre, Dinero.redondear($0.total / divisor)) }
            return resultado
        }
    }

    func sumar(desde: Date, hasta: Date, sujeto: Sujeto) -> Suma {
        let deGasto = categoriasDeGasto
        let hijas = sujeto.categoria.map { categoria in
            Set(datos.categorias.filter { $0.padreID == categoria.id }.map(\.id))
        } ?? []
        let comercioPlegado = sujeto.comercio.map(Texto.plegado)
        var suma = Suma()
        for movimiento in movimientos(desde: desde, hasta: hasta) {
            if let categoria = sujeto.categoria {
                guard let id = movimiento.categoriaID, id == categoria.id || hijas.contains(id) else { continue }
            } else if let comercioPlegado {
                guard plegado(movimiento.comercio) == comercioPlegado
                        || plegado(movimiento.conceptoOriginal) == comercioPlegado else { continue }
            }
            if let aporte = Clasificador.aporteAlGasto(movimiento, categoriasDeGasto: deGasto) {
                suma.gasto += aporte
                if aporte > 0 { suma.pagos += 1 }
                suma.porCategoria[movimiento.categoriaID, default: 0] += aporte
                let comercio = nombreDelComercio(movimiento)
                if !comercio.nombre.isEmpty {
                    suma.porComercio[comercio.plegado, default: (comercio.nombre, 0)].total += aporte
                }
            } else if let ingreso = Clasificador.ingreso(movimiento, categoriasDeGasto: deGasto) {
                suma.ingresos += ingreso
            }
        }
        return suma
    }

    /// Lo de un periodo. `dias` lo corta a sus primeros días («a estas alturas»); en una media,
    /// corta cada mes.
    func medir(_ periodo: Periodo, _ sujeto: Sujeto, dias: Int? = nil) -> Suma {
        if periodo.esMedia {
            let primero = Mes(contiene: periodo.desde, calendario: calendario)
            var total = Suma()
            for indice in 0..<periodo.mesesDeMedia {
                let mes = primero.desplazado(indice)
                let desde = mes.inicio(calendario: calendario)
                var hasta = mes.siguiente.inicio(calendario: calendario)
                if let dias { hasta = min(hasta, reloj.dia(desde, mas: dias)) }
                total.añadir(sumar(desde: desde, hasta: hasta, sujeto: sujeto))
            }
            return total.dividida(entre: periodo.mesesDeMedia)
        }
        var hasta = periodo.hasta
        if let dias { hasta = min(hasta, reloj.dia(periodo.desde, mas: dias)) }
        return sumar(desde: periodo.desde, hasta: hasta, sujeto: sujeto)
    }

    /// Cómo se compara un periodo con una media mensual.
    enum FormaDeMedia: Equatable {
        /// Un mes entero frente a un mes medio.
        case unMes
        /// Varios meses enteros frente a otros tantos meses medios.
        case variosMeses(Int)
        /// Un periodo en curso frente a lo que se suele llevar a estas alturas.
        case aEstasAlturas
        /// Unos días frente a esos mismos días de los meses de la media.
        case mismosDias(unoSolo: Bool)
    }

    /// Una media mensual llevada a la medida de `periodo`, para poder compararlos: por cada mes
    /// entero del periodo, un mes medio; por cada trozo de mes, esos mismos días de un mes medio.
    /// Un periodo en curso cuenta hasta hoy. Sin esto, cuatro meses frente a «tu media» salían
    /// un 300 % por encima con el mismo gasto todos los meses.
    func mediaALaMedida(_ media: Periodo, de periodo: Periodo, _ sujeto: Sujeto) -> (suma: Suma, forma: FormaDeMedia) {
        let enCurso = periodo.contiene(hoy)
        let fin = enCurso ? min(periodo.hasta, reloj.dia(hoy, mas: 1)) : periodo.hasta
        let primeroDeLaMedia = Mes(contiene: media.desde, calendario: calendario)
        let mesesDeLaMedia = (0..<media.mesesDeMedia).map { primeroDeLaMedia.desplazado($0) }

        var total = Suma()
        var enteros = 0
        var trozos = 0
        var mesMedio: Suma?
        var mes = Mes(contiene: periodo.desde, calendario: calendario)
        while mes.inicio(calendario: calendario) < fin {
            let inicioDelMes = mes.inicio(calendario: calendario)
            let finDelMes = mes.siguiente.inicio(calendario: calendario)
            let desde = max(periodo.desde, inicioDelMes)
            let hasta = min(fin, finDelMes)
            if desde == inicioDelMes && hasta == finDelMes {
                enteros += 1
                let entero = mesMedio ?? sumar(desde: media.desde, hasta: media.hasta, sujeto: sujeto)
                mesMedio = entero
                total.añadir(entero)
            } else {
                trozos += 1
                let saltados = reloj.dias(desde: inicioDelMes, hasta: desde)
                let dias = reloj.dias(desde: inicioDelMes, hasta: hasta)
                for otro in mesesDeLaMedia {
                    let suInicio = otro.inicio(calendario: calendario)
                    let suFin = otro.siguiente.inicio(calendario: calendario)
                    total.añadir(sumar(
                        desde: min(reloj.dia(suInicio, mas: saltados), suFin),
                        hasta: hasta == finDelMes ? suFin : min(reloj.dia(suInicio, mas: dias), suFin),
                        sujeto: sujeto))
                }
            }
            mes = mes.siguiente
        }

        let forma: FormaDeMedia
        if trozos == 0 {
            forma = enteros == 1 ? .unMes : .variosMeses(enteros)
        } else if enCurso && periodo.clase != .dia {
            forma = .aEstasAlturas
        } else {
            forma = .mismosDias(unoSolo: reloj.dias(desde: periodo.desde, hasta: fin) <= 1)
        }
        return (total.dividida(entre: media.mesesDeMedia), forma)
    }

    /// Lo que se dice cuando hay datos pero ningún mes entero con el que sacar una media.
    var sinMesesParaLaMedia: String {
        guard let primerDato else { return "Aún no tienes transacciones." }
        return "Todavía no puedo sacar esa media: hace falta al menos un mes entero de datos y tus transacciones empiezan el \(reloj.diaYMes(primerDato, conAño: true))."
    }

    /// El primer instante con datos.
    var primerDato: Date? { ordenados.first?.fecha }

    /// Una media con solo los meses enteros de los que hay datos (`MesesEnteros`); `nil` si no
    /// hay ninguno.
    func ajustada(_ periodo: Periodo) -> Periodo? {
        guard periodo.esMedia else { return periodo }
        guard let primerDato else { return nil }
        let primerMes = MesesEnteros.primero(conDatosDesde: primerDato, calendario: calendario)
        let ultimo = Mes(contiene: periodo.hasta.addingTimeInterval(-1), calendario: calendario)
        let inicio = max(Mes(contiene: periodo.desde, calendario: calendario), primerMes)
        guard inicio <= ultimo else { return nil }
        let meses = (ultimo.año - inicio.año) * 12 + ultimo.numero - inicio.numero + 1
        return meses == periodo.mesesDeMedia ? periodo : reloj.media(meses, hasta: ultimo)
    }

    /// El apartado de la pantalla de transacciones para un periodo y un sujeto.
    func apartado(_ titulo: String, _ periodo: Periodo, _ sujeto: Sujeto, dias: Int? = nil, ingresos: Bool = false) -> ApartadoEnlace {
        var hasta = periodo.hasta
        if let dias, !periodo.esMedia { hasta = min(hasta, reloj.dia(periodo.desde, mas: dias)) }
        return ApartadoEnlace(
            titulo: titulo, categoriaID: sujeto.categoria?.id, comercio: sujeto.categoria == nil ? sujeto.comercio : nil,
            desde: periodo.desde, hasta: hasta, ingresos: ingresos)
    }

    /// «de la semana pasada», «del 1 al 15 de noviembre», «de octubre».
    func dePeriodo(_ periodo: Periodo) -> String {
        let base = periodo.base
        if base.hasPrefix("del ") || base.hasPrefix("de ") || base.hasPrefix("desde ") { return base }
        if base.hasPrefix("el ") { return "del " + base.dropFirst(3) }
        return "de " + base
    }

    /// Las fechas exactas cuando el nombre no las dice: «Verano de 2026: del 1 jun al 31 ago».
    func fechasSiHaceFalta(_ periodo: Periodo) -> String? {
        switch periodo.clase {
        case .dia, .mes, .año, .fechas: return nil
        case .media:
            let primero = Mes(contiene: periodo.desde, calendario: calendario)
            let ultimo = Mes(contiene: periodo.hasta.addingTimeInterval(-1), calendario: calendario)
            return "\(periodo.titulo): de \(reloj.nombreMes(primero)) a \(reloj.nombreMes(ultimo))."
        default:
            let ultimoDia = reloj.dia(periodo.hasta, mas: -1)
            return "\(periodo.titulo): del \(reloj.fechaCorta(periodo.desde)) al \(reloj.fechaCorta(ultimoDia))."
        }
    }

    func fuente(_ periodo: Periodo) -> String {
        if periodo.esMedia {
            return "Calculado por la app con tus transacciones. " + (fechasSiHaceFalta(periodo) ?? "")
        }
        return ["Calculado por la app con tus transacciones \(dePeriodo(periodo)).", fechasSiHaceFalta(periodo)]
            .compactMap { $0 }.joined(separator: " ")
    }

    /// Si el periodo es anterior a los datos, lo que se dice en vez de una cifra.
    func sinDatos(_ periodo: Periodo) -> String? {
        guard let primerDato else { return "Aún no tienes transacciones." }
        if periodo.hasta <= primerDato {
            return "No tengo datos \(dePeriodo(periodo)): tus transacciones empiezan el \(reloj.diaYMes(primerDato, conAño: true))."
        }
        if periodo.desde > hoy {
            return "\(mayuscula(periodo.base)) aún no ha llegado."
        }
        return nil
    }

    // MARK: Respuestas para cualquier periodo

    func gastoEnPeriodo(_ consulta: Consulta, periodo pedido: Periodo, sujeto: Sujeto) -> RespuestaEmy {
        let respondida = Consulta(tipo: .gasto, periodo: consulta.periodo, categoria: sujeto.categoria?.nombre, comercio: sujeto.categoria == nil ? sujeto.comercio : nil)
        guard let periodo = ajustada(pedido) else {
            return RespuestaEmy(texto: sinMesesParaLaMedia, consulta: respondida, pose: .encoge)
        }
        if let aviso = sinDatos(periodo) { return RespuestaEmy(texto: aviso, consulta: respondida, pose: .encoge) }
        let nombre = sujeto.nombre ?? ""
        let suma = medir(periodo, sujeto)
        let pagos = suma.pagos == 1 ? "1 pago" : "\(suma.pagos) pagos"
        let texto: String
        if periodo.esMedia {
            texto = suma.gasto == 0
                ? "\(periodo.mesesDeMedia == 1 ? "En el último mes" : "En los últimos \(periodo.mesesDeMedia) meses") no tienes gastos en \(nombre)."
                : "\(mayuscula(periodo.base)) en \(nombre) es **\(dinero(suma.gasto))** al mes."
        } else if suma.pagos == 0 {
            texto = "\(mayuscula(periodo.nombre)) no tienes gastos en \(nombre)."
        } else if voz == .chispa {
            texto = "\(nombre) \(periodo.nombre): **\(dinero(suma.gasto))**, en \(pagos)."
        } else {
            texto = "\(mayuscula(periodo.nombre)) gastaste **\(dinero(suma.gasto))** en \(nombre), en \(pagos)."
        }
        return RespuestaEmy(
            texto: texto,
            enlace: suma.gasto == 0 && suma.pagos == 0 ? nil : .transacciones(
                titulo: periodo.esMedia ? "Ver las transacciones" : suma.pagos == 1 ? "Ver el pago" : "Ver los \(suma.pagos) pagos",
                apartados: [apartado(periodo.titulo, periodo, sujeto)]),
            fuente: fuente(periodo),
            sugerencias: periodo.esMedia ? ["¿En qué puedo ahorrar?"] : ["Compáralo con \(reloj.anterior(periodo).base)"],
            consulta: respondida)
    }

    func principalesEnPeriodo(_ consulta: Consulta, periodo pedido: Periodo) -> RespuestaEmy {
        guard let periodo = ajustada(pedido) else {
            return RespuestaEmy(texto: sinMesesParaLaMedia, consulta: consulta, pose: .encoge)
        }
        if let aviso = sinDatos(periodo) { return RespuestaEmy(texto: aviso, consulta: consulta, pose: .encoge) }
        let suma = medir(periodo, Sujeto())
        let porCategoria = suma.porCategoria.filter { $0.value > 0 }.sorted { $0.value > $1.value }
        guard let primero = porCategoria.first, suma.gasto > 0 else {
            return RespuestaEmy(texto: "\(mayuscula(periodo.nombre)) no tienes gastos.", consulta: consulta)
        }
        let nombre = { (id: UUID?) in datos.categorias.first { $0.id == id }?.nombre ?? "Sin categoría" }
        let inicio = periodo.esMedia
            ? "\(mayuscula(periodo.base)) es **\(dinero(suma.gasto))** al mes."
            : "\(mayuscula(periodo.nombre)) gastaste **\(dinero(suma.gasto))**."
        return RespuestaEmy(
            texto: "\(inicio) Donde más: **\(nombre(primero.key))**, el \(porcentaje(primero.value / suma.gasto)) del total.",
            barras: porCategoria.prefix(3).map { gasto in
                BarraRespuesta(titulo: nombre(gasto.key), valor: dinero(gasto.value),
                               fraccion: gasto.value / primero.value, categoriaID: gasto.key)
            },
            fuente: fuente(periodo),
            sugerencias: periodo.esMedia ? ["¿En qué puedo ahorrar?"] : ["Compáralo con \(reloj.anterior(periodo).base)"],
            consulta: consulta)
    }

    func ingresosOAhorroEnPeriodo(_ consulta: Consulta, periodo pedido: Periodo, ahorro: Bool) -> RespuestaEmy {
        guard let periodo = ajustada(pedido) else {
            return RespuestaEmy(texto: sinMesesParaLaMedia, consulta: consulta, pose: .encoge)
        }
        if let aviso = sinDatos(periodo) { return RespuestaEmy(texto: aviso, consulta: consulta, pose: .encoge) }
        let suma = medir(periodo, Sujeto())
        let enCurso = periodo.contiene(hoy)
        let sugerencias = periodo.esMedia ? [] : ["Compáralo con \(reloj.anterior(periodo).base)"]
        guard ahorro else {
            let texto = periodo.esMedia
                ? "\(mayuscula(periodo.base)) de ingresos es **\(dinero(suma.ingresos))** al mes."
                : "\(mayuscula(periodo.nombre)) \(enCurso ? "llevas ingresados" : "ingresaste") **\(dinero(suma.ingresos))**."
            return RespuestaEmy(texto: texto, fuente: fuente(periodo), sugerencias: sugerencias, consulta: consulta)
        }
        guard suma.ingresos > 0, let tasa = Clasificador.tasa(suma.ahorro, sobre: suma.ingresos) else {
            return RespuestaEmy(
                texto: "\(mayuscula(periodo.nombre)) no hay ingresos, así que no hay ahorro que calcular.",
                sugerencias: sugerencias, consulta: consulta)
        }
        let texto = periodo.esMedia
            ? "\(mayuscula(periodo.base)) de ahorro es **\(dinero(suma.ahorro))** al mes, el \(porcentaje(tasa)) de lo que ingresas."
            : "\(mayuscula(periodo.nombre)) \(enCurso ? "llevas ahorrados" : "ahorraste") **\(dinero(suma.ahorro))**, el \(porcentaje(tasa)) de lo que ingresaste."
        return RespuestaEmy(texto: texto, fuente: fuente(periodo), sugerencias: sugerencias, consulta: consulta)
    }
}
