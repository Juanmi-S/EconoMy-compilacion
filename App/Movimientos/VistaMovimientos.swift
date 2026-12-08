import EconoMyCore
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Pestaña Transacciones: lista por mes con búsqueda y filtros (PRD, MOV-1 y MOV-3).
///
/// El mes y la búsqueda viven aquí; la lista de dentro pide a la base de datos solo ese mes
/// (o todas, mientras se busca), y por eso se vuelve a crear cuando cambian.
struct VistaMovimientos: View {
    @State private var mes: Mes
    @State private var busqueda = ""
    private let filtroCuenta: UUID?
    private let filtroCategoria: UUID?

    init(mes: Mes = Mes(contiene: .now), filtroCuenta: UUID? = nil, filtroCategoria: UUID? = nil) {
        _mes = State(initialValue: mes)
        self.filtroCuenta = filtroCuenta
        self.filtroCategoria = filtroCategoria
    }

    var body: some View {
        ListaDeMovimientos(mes: $mes, busqueda: $busqueda, filtroCuenta: filtroCuenta, filtroCategoria: filtroCategoria)
    }
}

/// La lista de la pestaña Transacciones, con las transacciones del mes elegido.
private struct ListaDeMovimientos: View {
    @Environment(\.modelContext) private var contexto
    @Query(sort: \MovimientoGuardado.fecha, order: .reverse) private var movimientos: [MovimientoGuardado]
    /// Lo que está por revisar, de cualquier mes: para la fila «Por revisar» de arriba.
    @Query(filter: Consultas.porRevisar()) private var porRevisar: [MovimientoGuardado]
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]

    @Binding var mes: Mes
    @Binding var busqueda: String
    @State private var filtroCuenta: UUID?
    @State private var filtroCategoria: UUID?
    @State private var filtroImporte: FiltroDeImporte?
    @State private var eligiendoImporte = false
    @State private var editando: MovimientoGuardado?
    @State private var creando = false
    @State private var borrado: Borrador.TransaccionBorrada?
    @State private var escaneando = false
    @State private var eligiendoArchivo = false
    @State private var eligiendoFotos = false
    @State private var fotosElegidas: [PhotosPickerItem] = []
    @State private var importacion: Importacion?
    @State private var importandoExtracto = false
    @State private var aviso: String?
    /// Por qué no se ha podido leer un archivo: se queda hasta que se cierra.
    @State private var errorDeLectura: String?
    @State private var memoria = Memoria<ResumenMes>()

    init(mes: Binding<Mes>, busqueda: Binding<String>, filtroCuenta: UUID?, filtroCategoria: UUID?) {
        _mes = mes
        _busqueda = busqueda
        _filtroCuenta = State(initialValue: filtroCuenta)
        _filtroCategoria = State(initialValue: filtroCategoria)
        // Al buscar se mira en todas; si no, solo se cargan las del mes.
        let buscando = !busqueda.wrappedValue.limpio.isEmpty
        _movimientos = Query(
            filter: buscando ? nil : Consultas.delMes(mes.wrappedValue),
            sort: \MovimientoGuardado.fecha, order: .reverse)
    }

    var body: some View {
        let grupos = agrupados
        let categoriasPorID = Dictionary(categorias.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
        let cuentasPorID = Dictionary(cuentas.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
        let pendientes = porRevisar.filter { $0.estado == .porRevisar }.count

        NavigationStack {
            List {
                // Es una fila y no un botón de la barra: el título grande y tres botones no caben.
                // Se enseña también al buscar.
                if pendientes > 0 {
                    Section {
                        NavigationLink {
                            VistaPorRevisar()
                        } label: {
                            EtiquetaDeFila(simbolo: "tray.full") {
                                Text(pendientes == 1 ? "1 transacción por revisar" : "\(pendientes) transacciones por revisar")
                            }
                        }
                        .accessibilityLabel("Por revisar")
                        .accessibilityValue(pendientes == 1 ? "1 transacción" : "\(pendientes) transacciones")
                    }
                }
                Section {
                    filaFiltros
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                // Al buscar se ocultan el mes y sus totales: ni siquiera se calculan.
                if busqueda.limpio.isEmpty {
                    let resumen = resumenDelMes
                    Section {
                        SelectorDeMes(
                            mes: $mes, entradas: resumen.ingresos, salidas: resumen.gastos,
                            filtro: hayFiltros ? descripcionFiltros : nil)
                    }
                }
                ForEach(grupos) { grupo in
                    Section(Formato.dia(grupo.dia)) {
                        ForEach(grupo.movimientos) { movimiento in
                            Button {
                                editando = movimiento
                            } label: {
                                FilaMovimiento(
                                    movimiento: movimiento,
                                    categoria: movimiento.categoriaID.flatMap { categoriasPorID[$0] },
                                    cuenta: movimiento.cuentaID.flatMap { cuentasPorID[$0] })
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .leading) {
                                if movimiento.estado == .porRevisar {
                                    Button {
                                        withAnimation { movimiento.estado = .confirmado }
                                        contexto.guardar()
                                    } label: {
                                        Label("Confirmar", systemImage: "checkmark")
                                    }
                                    .tint(.accentColor)
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    borrar(movimiento)
                                } label: {
                                    Label("Borrar", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .overlay {
                if grupos.isEmpty {
                    if busqueda.limpio.isEmpty && hayFiltros {
                        ContentUnavailableView {
                            Label("Nada con estos filtros", systemImage: "line.3.horizontal.decrease.circle")
                        } description: {
                            Text("No hay transacciones de \(descripcionFiltros) en \(Formato.mes(mes).lowercased()).")
                        } actions: {
                            Button("Quitar filtros") {
                                withAnimation { quitarFiltros() }
                            }
                        }
                    } else if busqueda.limpio.isEmpty {
                        ContentUnavailableView(
                            "Sin transacciones este mes",
                            systemImage: "tray",
                            description: Text("Cuando pagues con Apple Pay, aparecerán aquí solas. También puedes apuntar una con +."))
                    } else {
                        ContentUnavailableView.search(text: busqueda)
                    }
                }
            }
            .searchable(text: $busqueda, prompt: "Buscar comercio o nota")
            .listSectionSpacing(.compact)
            .navigationTitle("Transacciones")
            .tituloDePantalla(principal: true)
            .toolbar {
                // Importar va en su propio botón. Antes era el menú del «+» al mantenerlo pulsado
                // (`Menu(primaryAction:)`), pero en iOS 26 ese «+» no respondía al toque dentro
                // de la barra: apuntar una transacción, lo de todos los días, no hacía nada.
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            importandoExtracto = true
                        } label: {
                            Label("Importar extracto del banco", systemImage: "building.columns")
                        }
                        Button {
                            escaneando = true
                        } label: {
                            Label("Escanear ticket en papel", systemImage: "doc.viewfinder")
                        }
                        .disabled(!EscanerDeDocumentos.disponible)
                        Button {
                            eligiendoArchivo = true
                        } label: {
                            Label("Importar ticket (PDF o foto)", systemImage: "doc.badge.plus")
                        }
                        Button {
                            eligiendoFotos = true
                        } label: {
                            Label("Ticket desde Fotos", systemImage: "photo.on.rectangle")
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .accessibilityLabel("Importar")
                    .accessibilityHint("Extracto del banco o ticket")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Añadir transacción", systemImage: "plus") { creando = true }
                        .accessibilityHint("Apunta una transacción")
                }
            }
            .sheet(item: $editando) { movimiento in
                FormularioMovimiento(movimiento: movimiento)
            }
            .sheet(isPresented: $creando) {
                FormularioMovimiento(movimiento: nil)
            }
            .sheet(item: $importacion) { importacion in
                VistaImportarTicket(fuente: importacion.fuente)
            }
            .sheet(isPresented: $importandoExtracto) {
                VistaImportarExtracto { nuevas in
                    mostrarAviso(nuevas == 0 ? "No había transacciones nuevas."
                                 : nuevas == 1 ? "1 transacción importada. Está en Por revisar."
                                 : "\(nuevas) transacciones importadas. Están en Por revisar.")
                }
            }
            .fullScreenCover(isPresented: $escaneando) {
                EscanerDeDocumentos { paginas in
                    escaneando = false
                    let datos = paginas.compactMap { $0.jpegData(compressionQuality: 0.9) }
                    if !datos.isEmpty { importacion = Importacion(fuente: .imagenes(datos)) }
                }
                .ignoresSafeArea()
            }
            .fileImporter(isPresented: $eligiendoArchivo, allowedContentTypes: [.pdf, .image]) { resultado in
                guard case .success(let url) = resultado else { return }
                Task {
                    do {
                        importacion = Importacion(fuente: try await FuenteTicket.leer(url))
                    } catch {
                        errorDeLectura = (error as? ErrorTicket)?.errorDescription ?? "No se ha podido leer el archivo."
                    }
                }
            }
            // El selector de Fotos va en otro proceso: la app solo recibe las fotos elegidas, sin
            // pedir permiso para ver el carrete.
            .photosPicker(
                isPresented: $eligiendoFotos, selection: $fotosElegidas,
                maxSelectionCount: 5, matching: .images)
            .alert("No se ha podido leer el ticket", isPresented: Binding(
                get: { errorDeLectura != nil }, set: { if !$0 { errorDeLectura = nil } })
            ) {
                Button("Aceptar", role: .cancel) {}
            } message: {
                Text(errorDeLectura ?? "")
            }
            .onChange(of: fotosElegidas) { _, elegidas in
                guard !elegidas.isEmpty else { return }
                fotosElegidas = []
                Task { await importarFotos(elegidas) }
            }
            .safeAreaInset(edge: .bottom) {
                if borrado != nil {
                    HStack {
                        Text("Transacción borrada")
                        Spacer()
                        Button("Deshacer", action: deshacer)
                            .fontWeight(.semibold)
                    }
                    .padding()
                    .background(.regularMaterial, in: Capsule())
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if let aviso {
                    Text(aviso)
                        .padding()
                        .background(.regularMaterial, in: Capsule())
                        .padding()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    /// Las fotos elegidas en el carrete son las páginas de un ticket, en el orden elegido.
    private func importarFotos(_ elegidas: [PhotosPickerItem]) async {
        var fotos: [Data] = []
        for elegida in elegidas {
            if let datos = try? await elegida.loadTransferable(type: Data.self) { fotos.append(datos) }
        }
        do {
            importacion = Importacion(fuente: try FuenteTicket.deFotos(fotos))
        } catch {
            errorDeLectura = (error as? ErrorTicket)?.errorDescription ?? "No se han podido leer las fotos."
        }
    }

    /// Un aviso que se va solo (el resultado de importar). La barra sale abajo, lejos de donde
    /// está VoiceOver: se dice en voz alta.
    private func mostrarAviso(_ texto: String) {
        withAnimation { aviso = texto }
        Anuncios.decir(texto)
        Task {
            try? await Task.sleep(for: .seconds(4))
            if aviso == texto {
                withAnimation { aviso = nil }
            }
        }
    }

    /// Lo que entró y salió en el mes elegido, contando solo lo que pasa los filtros. Sin filtros
    /// son los números personales, sin las cuentas compartidas, como en Inicio. Se repite solo si
    /// cambian las transacciones que cuentan.
    private var resumenDelMes: ResumenMes {
        let compartidas = cuentasCompartidas
        let cuentan = movimientos
            .filter { mes.contiene($0.fecha) && pasaFiltros($0, compartidas: compartidas) }
            .map(\.nucleo)
        let categoriasNucleo = categorias.map(\.nucleo)
        return memoria.valor(firma: Firma.de(mes, cuentan, categoriasNucleo)) {
            CalculadoraDelMes.resumen(de: mes, movimientos: cuentan, categorias: categoriasNucleo)
        }
    }

    private var cuentasCompartidas: Set<UUID> { Set(cuentas.filter(\.compartida).map(\.id)) }

    /// Los tres filtros de la lista: cuenta, categoría e importe.
    private var filtros: FiltrosDeMovimientos {
        FiltrosDeMovimientos(cuenta: filtroCuenta, categoria: filtroCategoria, importe: filtroImporte)
    }

    /// Si el movimiento es de la cuenta, la categoría y el tramo de importes elegidos.
    private func pasaFiltros(_ movimiento: MovimientoGuardado, compartidas: Set<UUID>) -> Bool {
        filtros.admite(
            cuentaID: movimiento.cuentaID, categoriaID: movimiento.categoriaID, importe: movimiento.importe,
            compartidas: compartidas)
    }

    private var hayFiltros: Bool { filtros.hayAlguno }

    private func quitarFiltros() {
        filtroCuenta = nil
        filtroCategoria = nil
        filtroImporte = nil
    }

    /// «Supermercado», «Nómina», «Supermercado en Nómina» o «…, entre 10 y 50 €».
    private var descripcionFiltros: String {
        filtros.descripcion(
            cuenta: cuentas.first { $0.id == filtroCuenta }?.nombre,
            categoria: categorias.first { $0.id == filtroCategoria }?.nombre)
    }

    /// Los filtros bajo el buscador (DESIGN.md): siempre a la vista y diciendo qué filtran. Si
    /// no caben en una fila, el del importe baja a la segunda; con letra grande, uno debajo
    /// del otro.
    private var filaFiltros: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                botonesDeFiltro
                botonDeImporte
                botonDeQuitar
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { botonesDeFiltro }
                HStack(spacing: 8) {
                    botonDeImporte
                    botonDeQuitar
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                botonesDeFiltro
                botonDeImporte
                botonDeQuitar
            }
        }
        .buttonStyle(.borderless)
        .sheet(isPresented: $eligiendoImporte) {
            HojaFiltroDeImporte(filtro: $filtroImporte)
        }
    }

    private var botonDeImporte: some View {
        Button {
            eligiendoImporte = true
        } label: {
            EtiquetaFiltro(texto: filtroImporte?.etiqueta ?? "Cualquier importe", activo: filtroImporte != nil)
        }
        .accessibilityLabel("Filtrar por importe")
        .accessibilityValue(filtroImporte?.texto ?? "Cualquier importe")
    }

    @ViewBuilder private var botonDeQuitar: some View {
        if hayFiltros {
            Button("Quitar filtros", systemImage: "xmark.circle.fill") {
                withAnimation { quitarFiltros() }
            }
            .labelStyle(.iconOnly)
            .font(.title3)
            .foregroundStyle(.secondary)
            .frame(minWidth: 44, minHeight: 44)
        }
    }

    @ViewBuilder private var botonesDeFiltro: some View {
        let cuenta = cuentas.first { $0.id == filtroCuenta }?.nombre
        let categoria = categorias.first { $0.id == filtroCategoria }?.nombre
        Menu {
            Picker("Cuenta", selection: $filtroCuenta) {
                Text("Todas las cuentas").tag(UUID?.none)
                ForEach(cuentas) { cuenta in
                    Text(cuenta.nombre).tag(Optional(cuenta.id))
                }
            }
        } label: {
            EtiquetaFiltro(texto: cuenta ?? "Todas las cuentas", activo: cuenta != nil)
        }
        .accessibilityLabel("Filtrar por cuenta")
        .accessibilityValue(cuenta ?? "Todas las cuentas")
        Menu {
            Picker("Categoría", selection: $filtroCategoria) {
                Text("Todas las categorías").tag(UUID?.none)
                ForEach(categorias) { categoria in
                    Label(categoria.nombre, systemImage: categoria.icono).tag(Optional(categoria.id))
                }
            }
        } label: {
            EtiquetaFiltro(texto: categoria ?? "Todas las categorías", activo: categoria != nil)
        }
        .accessibilityLabel("Filtrar por categoría")
        .accessibilityValue(categoria ?? "Todas las categorías")
    }

    /// Al buscar se ignora el mes: se busca en todos. Los movimientos de las cuentas
    /// compartidas solo salen al filtrar por esa cuenta, igual que en los totales del mes.
    private var filtrados: [MovimientoGuardado] {
        ListaDeTransacciones.filtradas(
            movimientos, mes: mes, busqueda: busqueda, filtros: filtros, compartidas: cuentasCompartidas)
    }

    private var agrupados: [GrupoDia] {
        ListaDeTransacciones.porDias(filtrados)
    }

    /// Con la transacción se van su ticket y su enlace de traspaso; «Deshacer» los devuelve.
    private func borrar(_ movimiento: MovimientoGuardado) {
        let id = movimiento.id
        // Si no se ha podido borrar, sigue en la lista: no hay nada que deshacer.
        guard let copia = Borrador.borrarParaDeshacer(id, en: contexto) else { return }
        withAnimation { borrado = copia }
        // La barra sale abajo, lejos de donde está VoiceOver: se dice en voz alta.
        Anuncios.decir(Deshacer.anuncioDeBorrado)
        let espera = Deshacer.segundos(conAyuda: Anuncios.conAyuda)
        Task {
            try? await Task.sleep(for: .seconds(espera))
            if borrado?.movimiento.id == id {
                withAnimation { borrado = nil }
            }
        }
    }

    private func deshacer() {
        guard let borrado else { return }
        Borrador.deshacer(borrado, en: contexto)
        withAnimation { self.borrado = nil }
        Anuncios.decir(Deshacer.anuncioDeRecuperado)
    }
}

/// Un botón de filtro: lo que filtra y una flecha. Con un filtro puesto, en el color de acento.
private struct EtiquetaFiltro: View {
    let texto: String
    let activo: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(texto)
                .unaLineaSalvoConLetraGrande()
            Image(systemName: "chevron.down")
                .font(.caption.weight(.semibold))
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .foregroundStyle(activo ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        .background(
            activo ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
            in: .capsule)
        .contentShape(.capsule)
    }
}
