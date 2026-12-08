import Foundation

// «¿En qué puedo ahorrar?»: consejos a partir de las tendencias de los últimos meses.
//
// Compara los meses más recientes con los de antes (como mucho 3 con 6) y solo avisa de
// cambios que importan: al menos un 20 % y 20 € al mes. Cada consejo dice de dónde salen
// sus cifras y lleva a las transacciones que lo explican. No aconseja inversiones.

extension Contexto {

    struct Consejo {
        /// Lo que mueve al mes; ordena los consejos.
        var impacto: Decimal
        var texto: String
        var enlace: EnlaceRespuesta?
        /// Algo que va bien (va después de los avisos).
        var positivo = false
        /// Una frase para el resumen del mes.
        var corto: String
        /// Para no dar dos consejos de lo mismo.
        var clave: String
    }

    /// Los meses enteros con datos, del más antiguo al más reciente (como mucho 9). El primer
    /// mes no cuenta si está a medias (`MesesEnteros`).
    var mesesCompletos: [Mes] {
        MesesEnteros.anteriores(a: mesActual, primerDato: primerDato, maximo: 9, calendario: calendario).reversed()
    }

    func consejos(_ consulta: Consulta) -> RespuestaEmy {
        let categoria = buscarCategoria(consulta.categoria)
        let sujeto = Sujeto(categoria: categoria, comercio: categoria == nil ? consulta.comercio : nil)
        let respondida = Consulta(tipo: .consejos, categoria: categoria?.nombre, comercio: sujeto.comercio)
        let meses = mesesCompletos
        guard meses.count >= 3 else {
            let cuantos = ["ninguno", "uno", "dos"][meses.count]
            return RespuestaEmy(
                texto: "Para ver tendencias necesito al menos 3 meses enteros de datos y de momento tengo \(cuantos). Mientras, puedo decirte en qué gastas más o comparar dos meses.",
                sugerencias: ["¿En qué gasto más?", "Compara este mes con el pasado"], consulta: respondida, pose: .encoge)
        }
        let ventana = ventanas(meses)
        let elegidos = Array(listaDeConsejos(sujeto: sujeto, meses: meses).prefix(3))
        let avisos = elegidos.filter { !$0.positivo }
        let periodo = "tus últimos \(meses.count) meses"
        let sobre = sujeto.nombre.map { " \($0) en" } ?? ""

        let texto: String
        var pose = PoseEmy.explica
        if elegidos.isEmpty {
            texto = "He mirado\(sobre) \(periodo) y no veo nada que cambiar: tus gastos van en línea con los meses anteriores."
            pose = .celebra
        } else if avisos.isEmpty {
            texto = "He mirado\(sobre) \(periodo) y vas bien. Algunas cosas que he visto:"
            pose = .celebra
        } else {
            switch voz {
            case .cercana:
                texto = sujeto.esTodo
                    ? "He mirado \(periodo). Esto es lo que más te puede ayudar:"
                    : "He mirado\(sobre) \(periodo). Esto es lo que he visto:"
            case .animadora:
                texto = "¡He repasado\(sobre) \(periodo) y tengo ideas para ti!"
            case .chispa:
                texto = "\(mayuscula(String(periodo.dropFirst(4)))), en \(elegidos.count == 1 ? "una idea" : "\(elegidos.count) ideas"):"
            }
        }
        return RespuestaEmy(
            texto: texto,
            puntos: elegidos.map { PuntoRespuesta(texto: $0.texto, enlace: $0.enlace, positivo: $0.positivo) },
            fuente: "Comparo \(listaMeses(ventana.recientes)) con \(listaMeses(ventana.antes)). Las cifras las calcula la app con tus transacciones.",
            sugerencias: ["Compara este mes con mi media", "¿En qué gasto más?"],
            consulta: respondida, pose: pose)
    }

    /// Los meses recientes (como mucho 3) y los de antes (como mucho 6), sin pisarse.
    func ventanas(_ meses: [Mes]) -> (recientes: [Mes], antes: [Mes]) {
        let recientes = min(3, meses.count / 2)
        let antes = min(6, meses.count - recientes)
        return (Array(meses.suffix(recientes)), Array(meses.dropLast(recientes).suffix(antes)))
    }

    /// «noviembre», «octubre y noviembre», «de septiembre a noviembre».
    func listaMeses(_ meses: [Mes]) -> String {
        guard let primero = meses.first, let ultimo = meses.last else { return "" }
        switch meses.count {
        case 1: return reloj.nombreMes(primero)
        case 2: return "\(reloj.nombreMes(primero)) y \(reloj.nombreMes(ultimo))"
        default: return "de \(reloj.nombreMes(primero)) a \(reloj.nombreMes(ultimo))"
        }
    }

    /// «en noviembre», «en octubre y noviembre», «de septiembre a noviembre».
    func enMeses(_ meses: [Mes]) -> String { meses.count <= 2 ? "en \(listaMeses(meses))" : listaMeses(meses) }

    func periodo(de meses: [Mes]) -> Periodo {
        reloj.meses(meses.first ?? mesActual, meses.last ?? mesActual)
    }

    /// «unos 1900 €»: redondeado a la decena (a la unidad por debajo de 100 €), sin céntimos.
    func aproximado(_ importe: Decimal) -> String {
        let paso: Decimal = abs(importe) >= 100 ? 10 : 1
        var valor = importe / paso
        var redondeado = Decimal()
        NSDecimalRound(&redondeado, &valor, 0, .plain)
        return (redondeado * paso).formatted(.currency(code: "EUR").locale(Locale(identifier: "es_ES")).precision(.fractionLength(0)))
    }

    /// «3», «3,5».
    func veces(_ valor: Double) -> String {
        let redondeado = (valor * 10).rounded() / 10
        return redondeado == redondeado.rounded() ? "\(Int(redondeado))" : String(format: "%.1f", redondeado).replacingOccurrences(of: ".", with: ",")
    }

    /// Todos los consejos, ordenados: primero los avisos que más dinero mueven, luego lo que
    /// va bien. Uno por categoría, comercio o meta.
    func listaDeConsejos(sujeto: Sujeto, meses: [Mes]) -> [Consejo] {
        let (recientes, antes) = ventanas(meses)
        guard !recientes.isEmpty, !antes.isEmpty else { return [] }
        let periodoRecientes = periodo(de: recientes)
        let periodoAntes = periodo(de: antes)
        let r = Decimal(recientes.count)
        let b = Decimal(antes.count)
        var todos: [Consejo] = []

        // 1. Categorías que suben (o la que se pregunta).
        if sujeto.comercio == nil {
            let categorias = sujeto.categoria.map { [$0] }
                ?? datos.categorias.filter { $0.padreID == nil && !$0.esIngreso && $0.grupo != .ahorro }
            for categoria in categorias {
                let quien = Sujeto(categoria: categoria)
                let ahora = Dinero.redondear(sumar(desde: periodoRecientes.desde, hasta: periodoRecientes.hasta, sujeto: quien).gasto / r)
                let antesMedia = Dinero.redondear(sumar(desde: periodoAntes.desde, hasta: periodoAntes.hasta, sujeto: quien).gasto / b)
                let sube = ahora - antesMedia
                let enlace = EnlaceRespuesta.transacciones(titulo: "Ver transacciones", apartados: [
                    apartado(periodoRecientes.titulo, periodoRecientes, quien),
                    apartado(periodoAntes.titulo, periodoAntes, quien),
                ])
                if antesMedia > 0, sube >= 20, sube / antesMedia >= Decimal(string: "0.2")! {
                    todos.append(Consejo(
                        impacto: sube,
                        texto: "**\(categoria.nombre)** ha subido: \(dinero(ahora)) al mes \(enMeses(recientes)), frente a \(dinero(antesMedia)) \(enMeses(antes)). Si vuelves a lo de antes, te quedan **\(dinero(sube)) más al mes**.",
                        enlace: enlace,
                        corto: "\(categoria.nombre) ha subido \(dinero(sube)) al mes respecto a los meses anteriores.",
                        clave: "c\(categoria.id)"))
                } else if antesMedia == 0, ahora >= 20 {
                    todos.append(Consejo(
                        impacto: ahora,
                        texto: "**\(categoria.nombre)** es un gasto nuevo: \(dinero(ahora)) al mes \(enMeses(recientes)), y antes no tenías. Si no te compensa, son **\(dinero(ahora)) al mes**.",
                        enlace: enlace,
                        corto: "\(categoria.nombre) es un gasto nuevo: \(dinero(ahora)) al mes.",
                        clave: "c\(categoria.id)"))
                } else if sujeto.categoria != nil {
                    let baja = antesMedia > 0 && -sube >= 10 && -sube / antesMedia >= Decimal(string: "0.15")!
                    todos.append(Consejo(
                        impacto: 0,
                        texto: baja
                            ? "**\(categoria.nombre)** ha bajado: \(dinero(ahora)) al mes \(enMeses(recientes)), frente a \(dinero(antesMedia)) \(enMeses(antes)). Así se hace."
                            : "**\(categoria.nombre)** está en tu línea: \(dinero(ahora)) al mes \(enMeses(recientes)), frente a \(dinero(antesMedia)) \(enMeses(antes)).",
                        enlace: enlace, positivo: true, corto: "", clave: "c\(categoria.id)"))
                }
            }
        }

        // 2. El comercio que se pregunta: si sube, por qué (más visitas o compras más caras).
        if let comercio = sujeto.comercio {
            let sumaAhora = sumar(desde: periodoRecientes.desde, hasta: periodoRecientes.hasta, sujeto: sujeto)
            let sumaAntes = sumar(desde: periodoAntes.desde, hasta: periodoAntes.hasta, sujeto: sujeto)
            let ahora = Dinero.redondear(sumaAhora.gasto / r)
            let antesMedia = Dinero.redondear(sumaAntes.gasto / b)
            let vecesAhora = Double(sumaAhora.pagos) / Double(recientes.count)
            let vecesAntes = Double(sumaAntes.pagos) / Double(antes.count)
            let ticketAhora = sumaAhora.pagos > 0 ? sumaAhora.gasto / Decimal(sumaAhora.pagos) : 0
            let ticketAntes = sumaAntes.pagos > 0 ? sumaAntes.gasto / Decimal(sumaAntes.pagos) : 0
            let sube = ahora - antesMedia
            let enlace = EnlaceRespuesta.transacciones(titulo: "Ver transacciones", apartados: [
                apartado(periodoRecientes.titulo, periodoRecientes, sujeto),
                apartado(periodoAntes.titulo, periodoAntes, sujeto),
            ])
            if antesMedia > 0, sube >= 10, sube / antesMedia >= Decimal(string: "0.15")! {
                let motivo: String
                if vecesAhora > vecesAntes * 1.15 && ticketAhora <= ticketAntes * Decimal(string: "1.1")! {
                    motivo = " Vas más veces: unas \(veces(vecesAhora)) al mes, antes \(veces(vecesAntes))."
                } else if ticketAhora > ticketAntes * Decimal(string: "1.15")! && vecesAhora <= vecesAntes * 1.1 {
                    motivo = " Cada compra sale más cara: \(dinero(ticketAhora)) de media, antes \(dinero(ticketAntes))."
                } else {
                    motivo = " Vas más veces (\(veces(vecesAhora)) al mes, antes \(veces(vecesAntes))) y gastas más cada vez (\(dinero(ticketAhora)), antes \(dinero(ticketAntes)))."
                }
                todos.append(Consejo(
                    impacto: sube,
                    texto: "En **\(comercio)** gastas \(dinero(ahora)) al mes \(enMeses(recientes)), frente a \(dinero(antesMedia)) \(enMeses(antes)).\(motivo) Si vuelves a lo de antes, te quedan **\(dinero(sube)) más al mes**.",
                    enlace: enlace, corto: "En \(comercio) gastas \(dinero(sube)) más al mes que antes.", clave: "m\(Texto.plegado(comercio))"))
            } else if sumaAhora.pagos > 0 {
                todos.append(Consejo(
                    impacto: 0,
                    texto: "En **\(comercio)** estás en tu línea: unos \(aproximado(ahora)) al mes \(enMeses(recientes)), \(Plural.de(texto: veces(vecesAhora), "compra", "compras")) de \(dinero(ticketAhora)) de media.",
                    enlace: enlace, positivo: true, corto: "", clave: "m\(Texto.plegado(comercio))"))
            }
        }

        // 3. El ritmo de este mes frente a lo de costumbre a estas alturas.
        let dia = calendario.component(.day, from: hoy)
        let diasDelMes = calendario.range(of: .day, in: .month, for: mesActual.inicio(calendario: calendario))?.count ?? 30
        if dia >= 5 && dia <= diasDelMes - 2 {
            let ultimos = Array(meses.suffix(3))
            var hastaHoy = Decimal(0)
            var enteros = Decimal(0)
            for mes in ultimos {
                let desde = mes.inicio(calendario: calendario)
                let fin = mes.siguiente.inicio(calendario: calendario)
                hastaHoy += sumar(desde: desde, hasta: min(fin, reloj.dia(desde, mas: dia)), sujeto: sujeto).gasto
                enteros += sumar(desde: desde, hasta: fin, sujeto: sujeto).gasto
            }
            let cuantos = Decimal(ultimos.count)
            let sueleLlevar = Dinero.redondear(hastaHoy / cuantos)
            let sueleMes = Dinero.redondear(enteros / cuantos)
            let llevas = sumar(desde: mesActual.inicio(calendario: calendario), hasta: reloj.dia(hoy, mas: 1), sujeto: sujeto).gasto
            let prevision = llevas + max(0, sueleMes - sueleLlevar)
            let exceso = prevision - sueleMes
            if exceso >= max(30, sueleMes / 10) {
                let enQue = sujeto.nombre.map { " en \($0)" } ?? ""
                todos.append(Consejo(
                    impacto: exceso,
                    texto: "Este mes vas por encima de lo normal\(enQue): llevas **\(dinero(llevas))** y a estas alturas sueles llevar \(dinero(sueleLlevar)). A este ritmo acabarás en unos **\(aproximado(prevision))**, \(aproximado(exceso)) más que de costumbre.",
                    enlace: .transacciones(titulo: "Ver las de este mes", apartados: [apartado("Este mes", reloj.mes(mesActual), sujeto)]),
                    corto: "Este mes vas por encima de lo normal\(enQue): a este ritmo, unos \(aproximado(exceso)) más que de costumbre.",
                    clave: "ritmo"))
            }
        }

        // 4. Pagos recurrentes que suben de precio o que son nuevos.
        let recurrentes = self.recurrentes(al: hoy)
            .filter { recurrente in
                guard !recurrente.esIngreso else { return false }
                if let categoria = sujeto.categoria { return recurrente.categoriaID == categoria.id }
                if let comercio = sujeto.comercio { return recurrente.clave == Texto.plegado(NormalizadorDeComercios.limpiar(comercio)) }
                return true
            }
        var nuevos: [Recurrente] = []
        for recurrente in recurrentes {
            // Solo los cargos de esta serie: el mismo comercio puede cobrar dos cosas distintas.
            let historial = recurrente.movimientos.compactMap { movimiento(conID: $0) }
            guard let primera = historial.first else { continue }
            if primera.fecha >= periodoRecientes.desde { nuevos.append(recurrente) }
            guard recurrente.periodicidad != .semanal, historial.count >= 3, let ultimo = historial.last else { continue }
            let previos = historial.dropLast().suffix(2)
            guard let anterior = previos.last?.importe, previos.allSatisfy({ $0.importe == anterior }),
                  ultimo.importe <= anterior - Decimal(string: "0.5")!, ultimo.fecha >= periodoRecientes.desde else { continue }
            let antesPrecio = -anterior
            let ahoraPrecio = -ultimo.importe
            let (cada, alAño): (String, Decimal) = switch recurrente.periodicidad {
            case .mensual: ("al mes", 12)
            case .bimestral: ("cada dos meses", 6)
            case .trimestral: ("al trimestre", 4)
            case .semestral: ("al semestre", 2)
            case .anual: ("al año", 1)
            case .semanal: ("a la semana", 52)
            }
            let masAlAño = (ahoraPrecio - antesPrecio) * alAño
            todos.append(Consejo(
                impacto: masAlAño / 12,
                texto: "**\(recurrente.comercio)** ha subido de \(dinero(antesPrecio)) a \(dinero(ahoraPrecio)) \(cada): son **\(dinero(masAlAño)) más al año**. Mira si te compensa o si hay un plan más barato.",
                enlace: .transacciones(titulo: "Ver los cargos", apartados: [
                    apartado(recurrente.comercio, reloj.fechas(desde: periodoAntes.desde, hasta: reloj.dia(hoy, mas: 1)), Sujeto(comercio: recurrente.comercio)),
                ]),
                corto: "\(recurrente.comercio) ha subido de \(dinero(antesPrecio)) a \(dinero(ahoraPrecio)) \(cada).",
                clave: "r\(recurrente.clave)"))
        }
        if !nuevos.isEmpty {
            let total = nuevos.reduce(Decimal(0)) { $0 - $1.alMes }
            let nombres = lista(nuevos.map(\.comercio))
            let desde = Meses.nombre(recientes[0])
            todos.append(Consejo(
                impacto: total,
                texto: nuevos.count == 1
                    ? "Desde \(desde) tienes un pago recurrente nuevo, **\(nombres)**: \(dinero(total)) al mes. Revisa si lo usas."
                    : "Desde \(desde) tienes \(nuevos.count) pagos recurrentes nuevos (\(nombres)): **\(dinero(total)) al mes**. Revisa si los usas todos.",
                enlace: .recurrentes(titulo: "Ver pagos recurrentes"),
                corto: nuevos.count == 1
                    ? "Tienes un pago recurrente nuevo, \(nombres): \(dinero(total)) al mes."
                    : "Tienes \(nuevos.count) pagos recurrentes nuevos: \(dinero(total)) al mes.",
                clave: "nuevos"))
        }

        // 5. Presupuestos que se pasan mes tras mes, o que sobran.
        for presupuesto in datos.presupuestos where sujeto.comercio == nil && (sujeto.categoria == nil || presupuesto.categoriaID == sujeto.categoria?.id) {
            let nombre = datos.categorias.first { $0.id == presupuesto.categoriaID }?.nombre ?? "una categoría"
            let estado = { (mes: Mes) in
                Presupuestos.estado(
                    de: [presupuesto], mes: mes, movimientos: datos.movimientos, categorias: datos.categorias,
                    hoy: hoy, calendario: calendario).first
            }
            var pasados: [EstadoPresupuesto] = []
            for mes in meses.reversed() {
                guard let valor = estado(mes), valor.restante < 0 else { break }
                pasados.append(valor)
                if pasados.count == 3 { break }
            }
            if pasados.count >= 2 {
                let media = Dinero.redondear(pasados.reduce(Decimal(0)) { $0 + $1.gastado } / Decimal(pasados.count))
                todos.append(Consejo(
                    impacto: media - presupuesto.limite,
                    texto: "Llevas \(pasados.count) meses por encima del límite en **\(nombre)**: \(dinero(media)) de media con un límite de \(dinero(presupuesto.limite)). Puedes subir el límite a unos \(aproximado(media)) o buscar dónde recortar.",
                    enlace: .presupuestos(titulo: "Ver presupuestos"),
                    corto: "Llevas \(pasados.count) meses por encima del presupuesto de \(nombre).",
                    clave: "c\(presupuesto.categoriaID)"))
                continue
            }
            let ultimos = meses.suffix(3).compactMap(estado)
            if ultimos.count == 3, ultimos.allSatisfy({ $0.gastado <= presupuesto.limite * Decimal(string: "0.6")! }) {
                let media = Dinero.redondear(ultimos.reduce(Decimal(0)) { $0 + $1.gastado } / 3)
                todos.append(Consejo(
                    impacto: 0,
                    texto: "En **\(nombre)** te sobran unos \(aproximado(presupuesto.limite - media)) cada mes: gastas \(dinero(media)) de \(dinero(presupuesto.limite)). Puedes bajar el límite y pasar la diferencia a una meta.",
                    enlace: .presupuestos(titulo: "Ver presupuestos"), positivo: true, corto: "",
                    clave: "c\(presupuesto.categoriaID)"))
            }
        }

        // 6. Metas: si llegas a tiempo a tu ritmo de ahorro.
        if sujeto.esTodo {
            let cuantos = min(3, meses.count)
            let inicio = meses[meses.count - cuantos].inicio(calendario: calendario).addingTimeInterval(-1)
            let fin = (meses.last ?? mesActual).siguiente.inicio(calendario: calendario).addingTimeInterval(-1)
            for meta in datos.metas {
                guard let cuenta = datos.cuentas.first(where: { $0.id == meta.cuentaID }) else { continue }
                let saldo = { (fecha: Date) in
                    Saldos.saldo(de: cuenta, movimientos: datos.movimientos, cartera: datos.cartera, al: fecha, calendario: calendario)
                }
                let progreso = Ahorro.progreso(de: meta, ahorrado: saldo(hoy), hoy: hoy, calendario: calendario)
                guard !progreso.conseguida else { continue }
                let ritmo = Dinero.redondear((saldo(fin) - saldo(inicio)) / Decimal(cuantos))
                let mesesHasta = { (alMes: Decimal) -> Int in
                    Int(min(600, NSDecimalNumber(decimal: progreso.falta / alMes).doubleValue.rounded(.up)))
                }
                if let necesario = progreso.aportacionMensual {
                    if ritmo + 1 < necesario {
                        todos.append(Consejo(
                            impacto: necesario - max(ritmo, 0),
                            texto: "Para llegar a tiempo a «\(meta.nombre)» necesitas apartar **\(dinero(necesario)) al mes**; ahora apartas unos \(aproximado(max(ritmo, 0))).",
                            corto: "Para llegar a tiempo a «\(meta.nombre)» necesitas apartar \(dinero(necesario)) al mes.",
                            clave: "g\(meta.id)"))
                    } else {
                        todos.append(Consejo(
                            impacto: 0, texto: "Vas bien con «\(meta.nombre)»: a tu ritmo, unos \(aproximado(ritmo)) al mes, llegas a tiempo.",
                            positivo: true, corto: "", clave: "g\(meta.id)"))
                    }
                } else if ritmo > 0 {
                    let llegada = mesActual.desplazado(mesesHasta(ritmo))
                    let conMas = mesActual.desplazado(mesesHasta(ritmo + 50))
                    todos.append(Consejo(
                        impacto: 0,
                        texto: "A tu ritmo, unos \(aproximado(ritmo)) al mes, llegas a «\(meta.nombre)» en \(reloj.nombreMes(llegada, conAño: true)). Con 50 € más al mes, en \(reloj.nombreMes(conMas, conAño: true)).",
                        positivo: true, corto: "", clave: "g\(meta.id)"))
                } else {
                    todos.append(Consejo(
                        impacto: 1,
                        texto: "«\(meta.nombre)» no ha crecido en los últimos \(cuantos) meses. Te faltan \(dinero(progreso.falta)).",
                        corto: "«\(meta.nombre)» no ha crecido en los últimos \(cuantos) meses.", clave: "g\(meta.id)"))
                }
            }
        }

        var vistas = Set<String>()
        return todos
            .sorted { ($0.positivo ? 1 : 0, -$0.impacto, $0.clave) < ($1.positivo ? 1 : 0, -$1.impacto, $1.clave) }
            .filter { vistas.insert($0.clave).inserted }
    }
}
