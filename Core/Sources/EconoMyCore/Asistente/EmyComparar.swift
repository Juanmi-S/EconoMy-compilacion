import Foundation

// «¿Gasté más en octubre que en marzo?», «Compara noviembre con noviembre del año pasado»,
// «¿Gasto más en Mercadona o en Carrefour?», «¿Voy por encima de lo normal?».
//
// Los dos lados se calculan con las mismas reglas que el resto de la app. Si uno de los dos
// periodos está en curso, el otro se corta en el mismo día («a estas alturas»), para no
// comparar dos días con un mes entero.

extension Contexto {

    func comparar(_ consulta: Consulta) -> RespuestaEmy {
        var medida = consulta.medida ?? .gasto
        let frente = consulta.frente ?? LadoComparado()
        let categoriaA = buscarCategoria(consulta.categoria)
        let categoriaB = buscarCategoria(frente.categoria)
        var a = Sujeto(categoria: categoriaA, comercio: categoriaA == nil ? consulta.comercio : nil)
        var b = categoriaB != nil || frente.comercio != nil
            ? Sujeto(categoria: categoriaB, comercio: categoriaB == nil ? frente.comercio : nil) : a
        if medida == .gasto, a.categoria?.esIngreso == true { medida = .ingresos }
        if medida == .ahorro {
            a = Sujeto()
            b = Sujeto()
        }
        let distintos = a != b

        // Los periodos: sin decirlo, este mes frente al anterior o, con dos comercios o
        // categorías, los últimos tres meses de los dos.
        var periodoA = consulta.periodo == .sinIndicar
            ? (distintos ? reloj.ultimosMeses(3) : reloj.mes(mesActual))
            : consulta.periodo.periodo(hoy: hoy, calendario: calendario)
        var periodoB = frente.periodo != .sinIndicar
            ? frente.periodo.periodo(hoy: hoy, calendario: calendario)
            : distintos ? periodoA : reloj.anterior(periodoA)
        if periodoA.esMedia && !periodoB.esMedia { swap(&periodoA, &periodoB) }
        if periodoB.esMedia && !periodoA.esMedia {
            // La media, de los meses anteriores al periodo con el que se compara.
            periodoB = reloj.media(periodoB.mesesDeMedia, hasta: Mes(contiene: periodoA.desde, calendario: calendario).anterior)
        }
        if !distintos && periodoA == periodoB { periodoB = reloj.anterior(periodoA) }

        let respondida = Consulta(
            tipo: .comparar, periodo: consulta.periodo, categoria: a.categoria?.nombre,
            comercio: a.categoria == nil ? a.comercio : nil,
            frente: LadoComparado(
                periodo: frente.periodo, categoria: distintos ? b.categoria?.nombre : nil,
                comercio: distintos && b.categoria == nil ? b.comercio : nil),
            medida: medida)

        guard let ladoA = ajustada(periodoA), let ladoB = ajustada(periodoB) else {
            return RespuestaEmy(
                texto: primerDato == nil ? "Aún no tienes transacciones que comparar." : sinMesesParaLaMedia,
                sugerencias: primerDato == nil ? [] : ["Compara este mes con el pasado"],
                consulta: respondida, pose: .encoge)
        }
        if let aviso = sinDatos(ladoA) ?? sinDatos(ladoB) {
            return RespuestaEmy(
                texto: aviso, sugerencias: ["Compara este mes con el pasado", "Compara este mes con mi media"],
                consulta: respondida, pose: .encoge)
        }
        periodoA = ladoA
        periodoB = ladoB

        // «A estas alturas»: si uno está en curso y el otro ya acabó, el que acabó se corta.
        let seCortan: Bool
        switch periodoA.clase {
        case .dia, .fechas: seCortan = false
        default: seCortan = periodoA != periodoB
        }
        let diasDe = { (periodo: Periodo) in reloj.dias(desde: periodo.desde, hasta: hoy) + 1 }
        let enCursoA = periodoA.contiene(hoy)
        let enCursoB = periodoB.contiene(hoy)
        // Una media no se corta: se lleva a la medida del otro periodo.
        let frenteAMedia = periodoB.esMedia && !periodoA.esMedia
        let cortarB = seCortan && enCursoA && !enCursoB && !periodoB.esMedia && periodoB.hasta <= hoy
        let cortarA = seCortan && enCursoB && !enCursoA && !periodoA.esMedia
        let diasB: Int? = cortarB ? diasDe(periodoA) : nil
        let diasA: Int? = cortarA ? diasDe(periodoB) : nil

        let sumaA = medir(periodoA, a, dias: diasA)
        let aMedida = frenteAMedia ? mediaALaMedida(periodoB, de: periodoA, b) : nil
        let sumaB = aMedida?.suma ?? medir(periodoB, b, dias: diasB)
        let mediaAlMes = periodoB.esMedia && (aMedida == nil || aMedida?.forma == .unMes)
        let valor = { (suma: Suma) -> Decimal in
            switch medida {
            case .gasto: suma.gasto
            case .ingresos: suma.ingresos
            case .ahorro: suma.ahorro
            }
        }
        let x = valor(sumaA)
        let y = valor(sumaB)
        let diferencia = x - y

        let verbo: (pasado: String, enCurso: String, habitual: String) = switch medida {
        case .gasto: ("gastaste", "llevas gastados", "sueles gastar")
        case .ingresos: ("ingresaste", "llevas ingresados", "sueles ingresar")
        case .ahorro: ("ahorraste", "llevas ahorrados", "sueles ahorrar")
        }
        let nombreA = a.nombre ?? ""
        let nombreB = b.nombre ?? ""
        let enA = a.nombre.map { " en \($0)" } ?? ""
        let mismoPeriodo = periodoA == periodoB

        // Las dos cifras.
        var texto: String
        if distintos && mismoPeriodo {
            texto = periodoA.esMedia
                ? "De media \(verbo.habitual) **\(dinero(x))** al mes en \(nombreA) y **\(dinero(y))** en \(nombreB)."
                : "\(mayuscula(periodoA.nombre)) \(enCursoA ? verbo.enCurso : verbo.pasado) **\(dinero(x))** en \(nombreA) y **\(dinero(y))** en \(nombreB)."
        } else if distintos {
            texto = "\(mayuscula(periodoA.nombre)) \(enCursoA ? verbo.enCurso : verbo.pasado) **\(dinero(x))** en \(nombreA); \(periodoB.nombre), **\(dinero(y))** en \(nombreB)."
        } else if let aMedida {
            let lado = "\(mayuscula(periodoA.nombre)) \(enCursoA ? verbo.enCurso : verbo.pasado) **\(dinero(x))**\(enA)."
            switch aMedida.forma {
            case .unMes:
                texto = "\(lado) \(mayuscula(periodoB.base)) es **\(dinero(y))** al mes."
            case let .variosMeses(meses):
                texto = "\(lado) Según \(periodoB.base), en \(meses) meses \(verbo.habitual) **\(dinero(y))**."
            case .aEstasAlturas:
                texto = "\(lado) Según \(periodoB.base), a estas alturas sueles llevar **\(dinero(y))**."
            case let .mismosDias(unoSolo):
                texto = "\(lado) Según \(periodoB.base), \(unoSolo ? "ese mismo día" : "esos mismos días") del mes \(verbo.habitual) **\(dinero(y))**."
            }
        } else if cortarB {
            texto = "\(mayuscula(periodoA.nombre)) \(verbo.enCurso) **\(dinero(x))**\(enA). A estas alturas \(dePeriodo(periodoB)) llevabas **\(dinero(y))**."
        } else if cortarA {
            texto = "A estas alturas \(dePeriodo(periodoA)) llevabas **\(dinero(x))**\(enA); \(periodoB.nombre) \(verbo.enCurso) **\(dinero(y))**."
        } else {
            texto = "\(mayuscula(periodoA.nombre)) \(enCursoA ? verbo.enCurso : verbo.pasado) **\(dinero(x))**\(enA) y \(periodoB.nombre), **\(dinero(y))**."
        }

        // La diferencia.
        let mejor = !distintos && (medida == .gasto ? diferencia < 0 : diferencia > 0)
        if diferencia == 0 {
            texto += " Lo mismo en los dos."
        } else {
            let cantidad = "\(dinero(abs(diferencia))) \(diferencia > 0 ? "más" : "menos")"
            // El porcentaje, salvo que no llegue al 1 % («−0 %» no dice nada).
            let fraccion = y > 0 ? abs(diferencia) / y : 0
            let tanto = fraccion >= Decimal(string: "0.005")! ? " (\(diferencia > 0 ? "+" : "−")\(porcentaje(fraccion)))" : ""
            if distintos && mismoPeriodo {
                texto += " En \(nombreA), **\(cantidad)**\(tanto)."
            } else {
                texto += voz == .chispa ? " **\(cantidad)**\(tanto)." : " Son **\(cantidad)**\(tanto)."
            }
            if mejor {
                switch voz {
                case .cercana: break
                case .animadora: texto += " ¡Bien hecho!"
                case .chispa: texto += " Así se hace."
                }
            }
        }

        // Qué lo explica.
        var lineas: [String] = []
        if !distintos {
            switch medida {
            case .gasto:
                if a.comercio != nil {
                    lineas = [visitas(sumaA, periodoA), visitas(sumaB, periodoB, alMes: mediaAlMes)]
                } else {
                    let cambios = a.categoria == nil
                        ? diferencias(sumaA.porCategoria, sumaB.porCategoria) { id in
                            datos.categorias.first { $0.id == id }?.nombre ?? "Sin categoría" }
                        : diferencias(
                            sumaA.porComercio.mapValues(\.total), sumaB.porComercio.mapValues(\.total)) { clave in
                            sumaA.porComercio[clave]?.nombre ?? sumaB.porComercio[clave]?.nombre ?? clave }
                    if !cambios.isEmpty {
                        texto += " Lo que más cambia:"
                        lineas = cambios
                    }
                }
            case .ahorro:
                lineas = ["Ingresos: **\(dinero(sumaA.ingresos))** frente a \(dinero(sumaB.ingresos)).",
                          "Gastos: **\(dinero(sumaA.gasto))** frente a \(dinero(sumaB.gasto))."]
            case .ingresos:
                break
            }
        } else if medida == .gasto {
            lineas = [visitas(sumaA, nil, nombre: nombreA), visitas(sumaB, nil, nombre: nombreB)]
        }

        // Las barras, el enlace y la fuente.
        let tituloA = distintos ? (mismoPeriodo ? nombreA : "\(nombreA) · \(periodoA.titulo)") : periodoA.titulo
        let tituloB = distintos ? (mismoPeriodo ? nombreB : "\(nombreB) · \(periodoB.titulo)") : periodoB.titulo
        let maximo = max(x, y, 0)
        let barras = [(tituloA, x), (tituloB, y)].map { titulo, importe in
            BarraRespuesta(
                titulo: titulo, valor: dinero(importe) + (mediaAlMes && titulo == tituloB ? " al mes" : ""),
                fraccion: maximo > 0 ? max(importe, 0) / maximo : 0, categoriaID: nil)
        }
        var enlace: EnlaceRespuesta?
        if medida != .ahorro {
            enlace = .transacciones(titulo: "Ver las transacciones", apartados: [
                apartado(tituloA, periodoA, a, dias: diasA, ingresos: medida == .ingresos),
                apartado(tituloB, periodoB, b, dias: diasB, ingresos: medida == .ingresos),
            ])
        }
        var fuente = ["Calculado por la app con tus transacciones."]
        for periodo in mismoPeriodo ? [periodoA] : [periodoA, periodoB] {
            if let fechas = fechasSiHaceFalta(periodo) { fuente.append(fechas) }
        }
        if let primerDato, !periodoB.esMedia, periodoB.desde < primerDato, periodoB.hasta > primerDato {
            fuente.append("De \(periodoB.base) solo tengo datos desde el \(reloj.diaYMes(primerDato)).")
        }

        var sugerencias: [String] = []
        if !distintos && !periodoB.esMedia && medida == .gasto { sugerencias.append("Compáralo con mi media") }
        if distintos && mismoPeriodo && periodoA == reloj.ultimosMeses(3) { sugerencias.append("¿Y este mes?") }
        if medida == .gasto { sugerencias.append("¿En qué puedo ahorrar?") }

        return RespuestaEmy(
            texto: texto, lineas: lineas, barras: barras, enlace: enlace, fuente: fuente.joined(separator: " "),
            sugerencias: sugerencias, consulta: respondida, pose: mejor ? .celebra : .explica)
    }

    /// Las tres partidas que más cambian de un lado a otro, con su signo: «Restaurantes: **+45,20 €**».
    func diferencias<Clave: Hashable>(
        _ ahora: [Clave: Decimal], _ antes: [Clave: Decimal], nombre: (Clave) -> String
    ) -> [String] {
        let cambios: [(clave: Clave, cambio: Decimal)] = Set(ahora.keys).union(antes.keys).map { clave in
            let cambio: Decimal = (ahora[clave] ?? 0) - (antes[clave] ?? 0)
            return (clave, cambio)
        }
        let ordenados = cambios
            .filter { abs($0.cambio) >= 1 }
            .sorted { primero, segundo in
                abs(primero.cambio) == abs(segundo.cambio)
                    ? nombre(primero.clave) < nombre(segundo.clave) : abs(primero.cambio) > abs(segundo.cambio)
            }
        return ordenados.prefix(3).map { elemento in
            let signo = elemento.cambio > 0 ? "+" : "−"
            let importe = dinero(abs(elemento.cambio))
            return "\(nombre(elemento.clave)): **\(signo)\(importe)**"
        }
    }

    /// «Octubre: 4 compras de 37,08 € de media.»
    func visitas(_ suma: Suma, _ periodo: Periodo?, nombre: String? = nil, alMes: Bool = true) -> String {
        let quien = nombre ?? periodo?.titulo ?? ""
        guard suma.pagos > 0 else { return "\(quien): ninguna compra." }
        let ticket = dinero(suma.gasto / Decimal(suma.pagos))
        if periodo?.esMedia == true {
            return "\(quien): \(suma.pagos == 1 ? "una compra" : "unas \(suma.pagos) compras")\(alMes ? " al mes" : "") de \(ticket) de media."
        }
        return "\(quien): \(suma.pagos == 1 ? "1 compra" : "\(suma.pagos) compras") de \(ticket) de media."
    }
}
