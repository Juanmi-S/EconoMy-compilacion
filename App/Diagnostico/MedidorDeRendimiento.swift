import EconoMyCore
import Foundation
import SwiftData

/// Mide cuánto tarda la app con miles de transacciones (TRD, Rendimiento): lo que hace cada
/// pantalla al abrirse, buscar e importar un extracto, con el mismo código que usan las
/// pantallas. Trabaja con datos inventados en una base de datos aparte, que borra al terminar:
/// no toca los reales.
enum MedidorDeRendimiento {
    /// Lo que se cronometra, en el orden en que se hace.
    enum Paso: String, CaseIterable, Sendable {
        case generar = "Generar"
        case guardar = "Guardar"
        case abrirLosDatos = "Abrir los datos"
        case inicio = "Abrir Inicio"
        case repintarInicio = "Volver a pintar Inicio"
        case pagosRecurrentes = "Abrir Pagos recurrentes"
        case repintarPagosRecurrentes = "Volver a pintar Pagos recurrentes"
        case presupuestos = "Abrir Presupuestos"
        case repintarPresupuestos = "Volver a pintar Presupuestos"
        case cuentas = "Abrir Cuentas"
        case repintarCuentas = "Volver a pintar Cuentas"
        case metas = "Abrir Metas"
        case repintarMetas = "Volver a pintar Metas"
        case transacciones = "Abrir Transacciones"
        case buscar = "Buscar en Transacciones"
        case seguirBuscando = "Otra letra en el buscador"
        case estadisticas = "Abrir Estadísticas"
        case estadisticasDelAnio = "Estadísticas del año"
        case borrar = "Borrar una transacción"
        case importar300 = "Importar 300 líneas"
        case importar5000 = "Importar 5000 líneas"

        /// Segundos que puede tardar como mucho en el iPhone, o `nil` si el paso solo prepara
        /// los datos. Abrir los datos y pintar Inicio son el arranque: entre los dos, menos de
        /// 1 segundo (PRD). Importar 300 líneas, menos de 3 (TRD). Lo que se repite a cada
        /// toque o a cada letra, una décima. Las pantallas que leen todas las transacciones al
        /// abrirse (Pagos recurrentes, Presupuestos, Cuentas y Metas) tienen lo mismo que
        /// Inicio y Estadísticas, y volver a pintarlas, lo mismo que volver a pintar Inicio.
        var objetivo: Double? {
            switch self {
            case .generar, .guardar: nil
            case .abrirLosDatos: 0.3
            case .inicio: 0.7
            case .repintarInicio, .seguirBuscando, .borrar: 0.1
            case .repintarPagosRecurrentes, .repintarPresupuestos, .repintarCuentas, .repintarMetas: 0.1
            case .transacciones, .buscar: 0.3
            case .estadisticas, .estadisticasDelAnio: 0.7
            case .pagosRecurrentes, .presupuestos, .cuentas, .metas: 0.7
            case .importar300: 3
            case .importar5000: 10
            }
        }
    }

    struct Medida: Identifiable, Equatable, Sendable {
        let nombre: String
        let segundos: Double
        /// Lo más que debería tardar en el iPhone, si el paso tiene objetivo.
        var objetivo: Double?

        var id: String { nombre }

        /// «Dentro del objetivo (menos de 0,7 s).», o `nil` si el paso no tiene objetivo.
        var textoDelObjetivo: String? {
            guard let objetivo else { return nil }
            let meta = "menos de \(objetivo.formatted(.number.locale(Formato.es))) s"
            return segundos < objetivo ? "Dentro del objetivo (\(meta))." : "Por encima del objetivo (\(meta))."
        }
    }

    /// Los tiempos y lo que ha salido de cada paso, para comprobar que se ha hecho de verdad.
    struct Informe: Equatable, Sendable {
        var medidas: [Medida] = []
        /// En qué se va el tiempo de «Abrir Inicio»: leer de la base de datos, pasar al núcleo,
        /// la firma y el cálculo. Es información, sin objetivo: no son pasos de `medidas`.
        var trozosDeInicio: [Medida] = []
        /// Transacciones del mes en curso que enseña la lista.
        var delMes = 0
        /// Transacciones que encuentra la búsqueda, en todos los meses.
        var encontradas = 0
        /// Transacciones que han creado las importaciones.
        var importadas = 0
        /// Pagos recurrentes que detecta la pantalla de Pagos recurrentes.
        var recurrentes = 0
        /// Presupuestos que enseña la pantalla de Presupuestos en el mes en curso.
        var presupuestos = 0
        /// Saldos que calcula la pantalla de Cuentas.
        var saldos = 0
        /// Metas con su progreso en la pantalla de Metas.
        var metas = 0
        var patrimonio: Decimal = 0

        func segundos(_ paso: Paso) -> Double? {
            medidas.first { $0.nombre == paso.rawValue }?.segundos
        }
    }

    /// Lo que se busca: con tilde y en dos palabras, como lo escribiría una persona.
    static let busqueda = "súper plaza"

    /// Genera `cantidad` transacciones inventadas, las guarda en un archivo aparte y hace con
    /// ellas lo que hace cada pantalla. Devuelve lo que ha tardado cada paso, en ese orden.
    ///
    /// Va en el hilo principal, que es donde trabajan las pantallas: lo que aquí tarde es lo que
    /// la app se queda sin responder. Entre paso y paso deja pintar.
    @MainActor
    static func medir(cantidad: Int, hoy: Date = .now) async -> Informe {
        var crono = Cronometro()
        var informe = Informe()

        let carpeta = FileManager.default.temporaryDirectory
            .appending(path: "medidor-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let archivo = carpeta.appending(path: "datos.store")

        crono.empezar()
        let datos = GeneradorDeDatos.generar(movimientos: cantidad, hasta: hoy)
        crono.anotar(.generar)
        await pausa()

        crono.empezar()
        do {
            let contexto = ModelContext(try Almacen.abrir(en: archivo))
            contexto.autosaveEnabled = false
            for categoria in datos.categorias { contexto.insert(CategoriaGuardada(categoria)) }
            for (orden, cuenta) in datos.cuentas.enumerated() { contexto.insert(CuentaGuardada(cuenta, orden: orden)) }
            for movimiento in datos.movimientos { contexto.insert(MovimientoGuardado(movimiento)) }
            // Unos límites y una meta, como los de quien usa Presupuestos y Metas.
            for categoria in datos.categorias.filter({ !$0.esIngreso && $0.padreID == nil }).prefix(4) {
                contexto.insert(PresupuestoGuardado(Presupuesto(categoriaID: categoria.id, limite: 300)))
            }
            let cuentaDeLaMeta = datos.cuentas.last?.id
            contexto.insert(MetaGuardada(Meta(nombre: "Viaje", objetivo: 5000, cuentaID: cuentaDeLaMeta)))
            try contexto.save()
            crono.anotar(.guardar)
        } catch {
            crono.anotar(.guardar, haFallado: true)
            informe.medidas = crono.medidas
            return informe
        }
        await pausa()

        // El archivo se vuelve a abrir, como al arrancar la app con los datos ya guardados.
        crono.empezar()
        guard let contenedor = try? Almacen.abrir(en: archivo) else {
            crono.anotar(.abrirLosDatos, haFallado: true)
            informe.medidas = crono.medidas
            return informe
        }
        crono.anotar(.abrirLosDatos)
        await pausa()

        // Inicio: lo lee todo y calcula patrimonio, mes, presupuestos, pagos y metas.
        crono.empezar()
        let deInicio = ModelContext(contenedor)
        var trozos = TrozosDeInicio()
        let guardado = CalculosInicio.Guardado(
            cuentas: leer(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)]), deInicio),
            movimientos: leer(FetchDescriptor<MovimientoGuardado>(), deInicio),
            categorias: leer(FetchDescriptor<CategoriaGuardada>(), deInicio),
            presupuestos: leer(FetchDescriptor<PresupuestoGuardado>(), deInicio),
            activos: leer(FetchDescriptor<ActivoGuardado>(), deInicio),
            operaciones: leer(FetchDescriptor<OperacionGuardada>(), deInicio),
            precios: leer(FetchDescriptor<PrecioGuardado>(), deInicio),
            metas: leer(FetchDescriptor<MetaGuardada>(sortBy: [SortDescriptor(\.nombre)]), deInicio),
            ajustes: leer(FetchDescriptor<AjusteRecurrenteGuardado>(), deInicio))
        trozos.anotar("Leer de la base de datos", crono.transcurrido)
        let memoriaDeInicio = Memoria<CalculosInicio>()
        _ = guardado.pendientes
        _ = guardado.sinApplePay
        let inicio = CalculosInicio.de(
            guardado, cuentaFondo: "", mesesFondo: 6, hoy: hoy, memoria: memoriaDeInicio,
            alMedir: { trozo, segundos in trozos.anotar(trozo, segundos) })
        crono.anotar(.inicio)
        informe.trozosDeInicio = trozos.medidas
        informe.patrimonio = inicio.datos.patrimonio
        await pausa()

        // Lo que cuesta volver a pintarla sin que haya cambiado nada: abrir un menú, volver atrás.
        crono.empezar()
        _ = guardado.pendientes
        _ = guardado.sinApplePay
        _ = CalculosInicio.de(guardado, cuentaFondo: "", mesesFondo: 6, hoy: hoy, memoria: memoriaDeInicio)
        crono.anotar(.repintarInicio)
        await pausa()

        // Pagos recurrentes: lo lee todo y detecta los que se repiten. Después, volver a pintarla.
        crono.empezar()
        let deRecurrentes = ModelContext(contenedor)
        let paraRecurrentes = (
            cuentas: leer(FetchDescriptor<CuentaGuardada>(), deRecurrentes),
            movimientos: leer(FetchDescriptor<MovimientoGuardado>(), deRecurrentes),
            categorias: leer(FetchDescriptor<CategoriaGuardada>(), deRecurrentes),
            ajustes: leer(FetchDescriptor<AjusteRecurrenteGuardado>(), deRecurrentes))
        let memoriaDeRecurrentes = Memoria<CalculosRecurrentes>()
        let recurrentes = CalculosRecurrentes.de(
            cuentas: paraRecurrentes.cuentas, movimientos: paraRecurrentes.movimientos,
            categorias: paraRecurrentes.categorias, ajustes: paraRecurrentes.ajustes, hoy: hoy,
            memoria: memoriaDeRecurrentes)
        crono.anotar(.pagosRecurrentes)
        informe.recurrentes = recurrentes.detectados.count
        await pausa()

        crono.empezar()
        _ = CalculosRecurrentes.de(
            cuentas: paraRecurrentes.cuentas, movimientos: paraRecurrentes.movimientos,
            categorias: paraRecurrentes.categorias, ajustes: paraRecurrentes.ajustes, hoy: hoy,
            memoria: memoriaDeRecurrentes)
        crono.anotar(.repintarPagosRecurrentes)
        await pausa()

        // Presupuestos: el mes en curso, y volver a pintarla.
        crono.empezar()
        let dePresupuestos = ModelContext(contenedor)
        let paraPresupuestos = (
            cuentas: leer(FetchDescriptor<CuentaGuardada>(), dePresupuestos),
            movimientos: leer(FetchDescriptor<MovimientoGuardado>(), dePresupuestos),
            categorias: leer(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]), dePresupuestos),
            presupuestos: leer(FetchDescriptor<PresupuestoGuardado>(), dePresupuestos))
        let memoriaDePresupuestos = Memoria<CalculosPresupuestos>()
        let deLosPresupuestos = CalculosPresupuestos.de(
            cuentas: paraPresupuestos.cuentas, movimientos: paraPresupuestos.movimientos,
            categorias: paraPresupuestos.categorias, presupuestos: paraPresupuestos.presupuestos,
            mes: Mes(contiene: hoy), hoy: hoy, memoria: memoriaDePresupuestos)
        crono.anotar(.presupuestos)
        informe.presupuestos = deLosPresupuestos.estados.count
        await pausa()

        crono.empezar()
        _ = CalculosPresupuestos.de(
            cuentas: paraPresupuestos.cuentas, movimientos: paraPresupuestos.movimientos,
            categorias: paraPresupuestos.categorias, presupuestos: paraPresupuestos.presupuestos,
            mes: Mes(contiene: hoy), hoy: hoy, memoria: memoriaDePresupuestos)
        crono.anotar(.repintarPresupuestos)
        await pausa()

        // Cuentas: el saldo de cada una, y volver a pintarla.
        crono.empezar()
        let deCuentas = ModelContext(contenedor)
        let paraCuentas = (
            cuentas: leer(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)]), deCuentas),
            movimientos: leer(FetchDescriptor<MovimientoGuardado>(), deCuentas),
            activos: leer(FetchDescriptor<ActivoGuardado>(), deCuentas),
            operaciones: leer(FetchDescriptor<OperacionGuardada>(), deCuentas),
            precios: leer(FetchDescriptor<PrecioGuardado>(), deCuentas))
        let memoriaDeCuentas = Memoria<CalculosCuentas>()
        let deLasCuentas = CalculosCuentas.de(
            cuentas: paraCuentas.cuentas, movimientos: paraCuentas.movimientos, activos: paraCuentas.activos,
            operaciones: paraCuentas.operaciones, precios: paraCuentas.precios, hoy: hoy, memoria: memoriaDeCuentas)
        crono.anotar(.cuentas)
        informe.saldos = deLasCuentas.saldos.count
        await pausa()

        crono.empezar()
        _ = CalculosCuentas.de(
            cuentas: paraCuentas.cuentas, movimientos: paraCuentas.movimientos, activos: paraCuentas.activos,
            operaciones: paraCuentas.operaciones, precios: paraCuentas.precios, hoy: hoy, memoria: memoriaDeCuentas)
        crono.anotar(.repintarCuentas)
        await pausa()

        // Metas: el fondo de emergencia (con el gasto medio de los últimos meses) y cada meta.
        crono.empezar()
        let deMetas = ModelContext(contenedor)
        let paraMetas = (
            cuentas: leer(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)]), deMetas),
            movimientos: leer(FetchDescriptor<MovimientoGuardado>(), deMetas),
            categorias: leer(FetchDescriptor<CategoriaGuardada>(), deMetas),
            activos: leer(FetchDescriptor<ActivoGuardado>(), deMetas),
            operaciones: leer(FetchDescriptor<OperacionGuardada>(), deMetas),
            precios: leer(FetchDescriptor<PrecioGuardado>(), deMetas),
            metas: leer(FetchDescriptor<MetaGuardada>(sortBy: [SortDescriptor(\.nombre)]), deMetas))
        let cuentaDelFondo = paraMetas.cuentas.first?.id.uuidString ?? ""
        let memoriaDeMetas = Memoria<CalculosMetas>()
        let deLasMetas = CalculosMetas.de(
            cuentas: paraMetas.cuentas, movimientos: paraMetas.movimientos, categorias: paraMetas.categorias,
            activos: paraMetas.activos, operaciones: paraMetas.operaciones, precios: paraMetas.precios,
            metas: paraMetas.metas, cuentaFondo: cuentaDelFondo, mesesFondo: 6, hoy: hoy, memoria: memoriaDeMetas)
        crono.anotar(.metas)
        informe.metas = deLasMetas.progresos.count
        await pausa()

        crono.empezar()
        _ = CalculosMetas.de(
            cuentas: paraMetas.cuentas, movimientos: paraMetas.movimientos, categorias: paraMetas.categorias,
            activos: paraMetas.activos, operaciones: paraMetas.operaciones, precios: paraMetas.precios,
            metas: paraMetas.metas, cuentaFondo: cuentaDelFondo, mesesFondo: 6, hoy: hoy, memoria: memoriaDeMetas)
        crono.anotar(.repintarMetas)
        await pausa()

        // Transacciones: solo las del mes, por días, con sus totales.
        crono.empezar()
        let deLaLista = ModelContext(contenedor)
        let mes = Mes(contiene: hoy)
        let delMes = leer(
            FetchDescriptor<MovimientoGuardado>(
                predicate: Consultas.delMes(mes), sortBy: [SortDescriptor(\.fecha, order: .reverse)]),
            deLaLista)
        let porRevisar = leer(FetchDescriptor<MovimientoGuardado>(predicate: Consultas.porRevisar()), deLaLista)
        let cuentas = leer(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)]), deLaLista)
        let categorias = leer(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]), deLaLista)
        let compartidas = Set(cuentas.filter(\.compartida).map(\.id))
        let sinFiltros = FiltrosDeMovimientos()
        let visibles = ListaDeTransacciones.filtradas(
            delMes, mes: mes, busqueda: "", filtros: sinFiltros, compartidas: compartidas)
        _ = ListaDeTransacciones.porDias(visibles)
        _ = CalculadoraDelMes.resumen(de: mes, movimientos: visibles.map(\.nucleo), categorias: categorias.map(\.nucleo))
        _ = porRevisar.filter { $0.estado == .porRevisar }.count
        crono.anotar(.transacciones)
        informe.delMes = visibles.count
        await pausa()

        // Buscar: se leen todas, de cualquier mes, y se filtran por lo escrito.
        crono.empezar()
        let todas = leer(
            FetchDescriptor<MovimientoGuardado>(sortBy: [SortDescriptor(\.fecha, order: .reverse)]), deLaLista)
        let encontradas = ListaDeTransacciones.filtradas(
            todas, mes: mes, busqueda: busqueda, filtros: sinFiltros, compartidas: compartidas)
        _ = ListaDeTransacciones.porDias(encontradas)
        crono.anotar(.buscar)
        informe.encontradas = encontradas.count
        await pausa()

        // Con las transacciones ya leídas, cada letra más solo vuelve a filtrar.
        crono.empezar()
        let conOtraLetra = ListaDeTransacciones.filtradas(
            todas, mes: mes, busqueda: busqueda + " 1", filtros: sinFiltros, compartidas: compartidas)
        _ = ListaDeTransacciones.porDias(conOtraLetra)
        crono.anotar(.seguirBuscando)
        await pausa()

        // Estadísticas: el mes en curso y, después, el año.
        crono.empezar()
        let deInformes = ModelContext(contenedor)
        let paraInformes = (
            cuentas: leer(FetchDescriptor<CuentaGuardada>(), deInformes),
            movimientos: leer(FetchDescriptor<MovimientoGuardado>(), deInformes),
            categorias: leer(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]), deInformes),
            tickets: leer(FetchDescriptor<TicketGuardado>(), deInformes))
        let memoriaDeInformes = Memoria<DatosPeriodo>()
        _ = DatosPeriodo.de(
            tipo: .mes, desplazamiento: 0, cuentas: paraInformes.cuentas, movimientos: paraInformes.movimientos,
            categorias: paraInformes.categorias, tickets: paraInformes.tickets, hoy: hoy, memoria: memoriaDeInformes)
        crono.anotar(.estadisticas)
        await pausa()

        crono.empezar()
        _ = DatosPeriodo.de(
            tipo: .anio, desplazamiento: 0, cuentas: paraInformes.cuentas, movimientos: paraInformes.movimientos,
            categorias: paraInformes.categorias, tickets: paraInformes.tickets, hoy: hoy, memoria: memoriaDeInformes)
        crono.anotar(.estadisticasDelAnio)
        await pausa()

        // Borrar una transacción deslizando en la lista, con lo que se va con ella.
        let aBorrar = datos.movimientos.isEmpty ? nil : datos.movimientos[datos.movimientos.count / 2].id
        crono.empezar()
        let deBorrar = ModelContext(contenedor)
        if let aBorrar, Borrador.borrarParaDeshacer(aBorrar, en: deBorrar) != nil {
            crono.anotar(.borrar)
        } else {
            crono.anotar(.borrar, haFallado: true)
        }
        await pausa()

        // Importar: lo último, porque añade transacciones. Las 5000 líneas, solo con una base
        // de datos de ese tamaño por lo menos.
        guard let cuenta = datos.cuentas.first?.id else {
            informe.medidas = crono.medidas
            return informe
        }
        var tandas: [(paso: Paso, lineas: Int, semilla: UInt64)] = [(.importar300, 300, 7)]
        if cantidad >= 5000 { tandas.append((.importar5000, 5000, 11)) }
        for tanda in tandas {
            let lineas = Self.lineas(tanda.lineas, hasta: hoy, semilla: tanda.semilla)
            crono.empezar()
            do {
                informe.importadas += try importar(lineas, en: cuenta, contenedor: contenedor, hoy: hoy)
                crono.anotar(tanda.paso)
            } catch {
                crono.anotar(tanda.paso, haFallado: true)
            }
            await pausa()
        }

        informe.medidas = crono.medidas
        return informe
    }

    /// Líneas de extracto inventadas, distintas de las que ya hay guardadas salvo lo que se
    /// repite cada mes (nómina y recibos), como al importar un extracto que pisa uno anterior.
    private static func lineas(_ cuantas: Int, hasta hoy: Date, semilla: UInt64) -> [LineaExtracto] {
        GeneradorDeDatos.generar(movimientos: cuantas, hasta: hoy, semilla: semilla).movimientos.map {
            LineaExtracto(
                fecha: $0.fecha, importe: $0.importe,
                concepto: $0.conceptoOriginal.isEmpty ? $0.comercio : $0.conceptoOriginal)
        }
    }

    /// Lo que hace la app al importar: concilia con lo guardado y guarda lo que resulta.
    @MainActor
    private static func importar(
        _ lineas: [LineaExtracto], en cuenta: UUID, contenedor: ModelContainer, hoy: Date
    ) throws -> Int {
        let contexto = ModelContext(contenedor)
        let existentes = leer(FetchDescriptor<MovimientoGuardado>(), contexto).map(\.nucleo)
        let reglas = leer(FetchDescriptor<ReglaGuardada>(), contexto).map(\.nucleo)
        let conciliacion = Conciliador.conciliar(lineas, cuentaID: cuenta, existentes: existentes, reglas: reglas)
        return try Importador.guardar(
            conciliacion.revisada(), cuenta: cuenta, archivo: "medidor.csv", ahora: hoy, en: contexto)
    }

    private static func leer<Modelo: PersistentModel>(
        _ consulta: FetchDescriptor<Modelo>, _ contexto: ModelContext
    ) -> [Modelo] {
        (try? contexto.fetch(consulta)) ?? []
    }

    /// Deja que la pantalla se pinte entre paso y paso.
    private static func pausa() async {
        try? await Task.sleep(for: .milliseconds(20))
    }
}

/// Lo que tarda cada trozo de abrir Inicio, para el informe: sin objetivo.
private struct TrozosDeInicio {
    private(set) var medidas: [MedidorDeRendimiento.Medida] = []

    mutating func anotar(_ nombre: String, _ segundos: Double) {
        medidas.append(MedidorDeRendimiento.Medida(nombre: nombre, segundos: segundos, objetivo: nil))
    }
}

/// Apunta lo que tarda cada paso.
private struct Cronometro {
    private let reloj = ContinuousClock()
    private var inicio: ContinuousClock.Instant
    private(set) var medidas: [MedidorDeRendimiento.Medida] = []

    init() {
        inicio = reloj.now
    }

    mutating func empezar() {
        inicio = reloj.now
    }

    /// Segundos desde el último `empezar`, sin apuntar ningún paso.
    var transcurrido: Double {
        let pasado = reloj.now - inicio
        return Double(pasado.components.seconds) + Double(pasado.components.attoseconds) / 1e18
    }

    mutating func anotar(_ paso: MedidorDeRendimiento.Paso, haFallado: Bool = false) {
        let transcurrido = reloj.now - inicio
        let segundos = Double(transcurrido.components.seconds) + Double(transcurrido.components.attoseconds) / 1e18
        medidas.append(MedidorDeRendimiento.Medida(
            nombre: haFallado ? "\(paso.rawValue) (ha fallado)" : paso.rawValue,
            segundos: segundos, objetivo: haFallado ? nil : paso.objetivo))
    }
}
