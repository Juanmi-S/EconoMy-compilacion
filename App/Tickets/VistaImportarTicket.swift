import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que se puede corregir en la revisión de un ticket, para saber si se ha tocado algo.
struct ContenidoDeTicketLeido: Equatable {
    var comercio: String
    var fecha: Date
    var total: String
    var cuentaID: UUID?
}

/// Lee un ticket, enseña lo leído para corregirlo y lo guarda: se adjunta al pago de Apple
/// Pay del mismo importe y día o, si no existe (por ejemplo, pagado en efectivo), crea el gasto.
struct VistaImportarTicket: View {
    let fuente: FuenteTicket?

    @Environment(\.dismiss) private var cerrar
    @Environment(\.modelContext) private var contexto
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query private var tickets: [TicketGuardado]
    /// Los pagos de los días del ticket, que son los únicos que pueden casar con él: se leen
    /// una vez por día elegido y no con cada pulsación en el total.
    @State private var memoriaDePagos = Memoria<[MovimientoGuardado]>()

    @State private var leido: TicketLeido?
    @State private var error: String?
    @State private var cuentaID: UUID?
    // Lo leído, para corregirlo antes de guardar.
    @State private var comercio = ""
    @State private var fecha = Date.now
    @State private var textoTotal = ""
    /// El ticket no traía fecha: se propone la de hoy y se dice.
    @State private var sinFechaLeida = false
    @State private var confirmarRepetido = false
    /// Cómo estaba la revisión al terminar de leer, para saber si hay algo que perder al cerrarla.
    @State private var inicial: ContenidoDeTicketLeido?
    @State private var descartando = false
    @State private var guardando = false
    @Environment(\.scenePhase) private var fase
    /// Sube cada vez que la app vuelve a primer plano: entra en la firma de los pagos recordados
    /// para releerlos, porque el pago del Atajo de Apple Pay entra con la app en segundo plano.
    @State private var vueltasAPrimerPlano = 0

    init(fuente: FuenteTicket?, leido: TicketLeido? = nil) {
        self.fuente = fuente
        _leido = State(initialValue: leido)
    }

    private var contenido: ContenidoDeTicketLeido {
        ContenidoDeTicketLeido(comercio: comercio, fecha: fecha, total: textoTotal, cuentaID: cuentaID)
    }

    /// `true` si se ha corregido algo de lo leído.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    /// Con un ticket leído, cancelar pregunta siempre: se perdería la lectura aunque no se corrija nada.
    private var hayAlgoQuePerder: Bool {
        leido != nil || hayCambios
    }

    /// El ticket con lo que se ha corregido, o `nil` si el total escrito no vale.
    private var corregido: Ticket? {
        guard let leido else { return nil }
        return Self.corregido(leido.ticket, comercio: comercio, fecha: fecha, textoTotal: textoTotal)
    }

    /// Lo leído con las correcciones del formulario. `nil` si el total no es un importe mayor que cero.
    static func corregido(_ ticket: Ticket, comercio: String, fecha: Date, textoTotal: String) -> Ticket? {
        guard let total = LectorDeImportes.tecleado(textoTotal), Dinero.redondear(abs(total)) > 0 else { return nil }
        return ticket.corregido(comercio: comercio, fecha: fecha, total: abs(total))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let leido {
                    revision(leido)
                } else if let error {
                    ContentUnavailableView {
                        Label("No se ha podido leer el ticket", systemImage: "doc.text.magnifyingglass")
                    } description: {
                        Text(error)
                    } actions: {
                        if fuente != nil {
                            Button("Reintentar") {
                                Task { await leer() }
                            }
                            .buttonStyle(.principal)
                        }
                    }
                } else {
                    ProgressView("Leyendo el ticket…")
                }
            }
            .listoEnElTeclado()
            .navigationTitle("Importar ticket")
            .navigationBarTitleDisplayMode(.inline)
            .descarteDeCambios(
                hayCambios: hayAlgoQuePerder, esNuevo: true, preguntando: $descartando,
                pregunta: "¿Descartar el ticket?"
            ) { cerrar() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayAlgoQuePerder, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: pulsarGuardar)
                        .disabled(corregido == nil)
                }
            }
            .confirmationDialog("Este ticket ya está importado", isPresented: $confirmarRepetido, titleVisibility: .visible) {
                Button("Guardar de todas formas", action: guardar)
            } message: {
                Text("Ya hay guardado un ticket de este comercio, de ese día y por ese total. Si lo guardas otra vez, sus productos contarán dos veces.")
            }
        }
        .onChange(of: fase) { _, nueva in
            if nueva == .active { vueltasAPrimerPlano += 1 }
        }
        .task {
            if let leido {
                rellenar(leido.ticket)
                return
            }
            await leer()
        }
    }

    // MARK: Revisión

    private func revision(_ leido: TicketLeido) -> some View {
        // Lo que se enseña es lo que se va a guardar: con el total corregido puede aparecer
        // el pago al que se adjunta, o dejar de estar repetido.
        let ticket = corregido ?? leido.ticket
        let pago = TicketsGuardados.emparejado(ticket, movimientos: pagosCercanos(a: ticket), tickets: tickets)
        let repetido = TicketsGuardados.yaImportado(ticket, en: tickets)

        return List {
            Section {
                TextField("Comercio", text: $comercio)
                DatePicker("Fecha", selection: $fecha, in: Cotas.fechas.lowerBound...Date.now.addingTimeInterval(86_400), displayedComponents: .date)
                    .environment(\.locale, Formato.es)
                LabeledContent("Total") {
                    TextField("0,00", text: $textoTotal)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .fontWeight(.semibold)
                        .accessibilityLabel("Total")
                }
                if let ultimos4 = ticket.ultimos4Tarjeta {
                    LabeledContent("Tarjeta", value: "··\(ultimos4)")
                } else if ticket.pagoEnEfectivo {
                    LabeledContent("Pago", value: "Efectivo")
                }
                Picker("Cuenta", selection: $cuentaID) {
                    Text("Sin cuenta").tag(UUID?.none)
                    ForEach(cuentas.filter { !$0.archivada }) { cuenta in
                        Text(cuenta.nombre).tag(Optional(cuenta.id))
                    }
                }
            } footer: {
                Text(Self.explicacion(
                    leido.metodo, ticket: ticket, sinFechaLeida: sinFechaLeida, totalValido: corregido != nil,
                    hayModelo: IA.actual.disponible))
            }

            Section {
                if repetido {
                    EtiquetaDeFila(simbolo: "exclamationmark.triangle.fill") { Text("Este ticket ya está importado.") }
                }
                if let pago {
                    EtiquetaDeFila(simbolo: "link") { Text("Se adjuntará al pago de \(pago.titulo) del \(Formato.fechaCorta(pago.fecha)).") }
                } else {
                    EtiquetaDeFila(simbolo: "plus.circle") { Text("Se creará un gasto nuevo de \(Formato.dinero(ticket.total)).") }
                }
            }

            if !ticket.lineas.isEmpty {
                Section("Por tipo de producto") {
                    ForEach(AnalisisDeProductos.gastoPorTipo(de: [ticket])) { fila in
                        FilaAdaptable {
                            HStack(spacing: 12) {
                                IconoCategoria(icono: fila.tipo.icono, color: fila.tipo.color, tamano: 28)
                                Text(fila.tipo.nombre)
                            }
                        } cifra: {
                            Text(Formato.dinero(fila.gasto)).monospacedDigit()
                        }
                    }
                }
                Section("Productos (\(ticket.lineas.count))") {
                    ForEach(Array(ticket.lineas.enumerated()), id: \.offset) { _, linea in
                        FilaProductoTicket(linea: linea)
                    }
                }
            }
        }
    }

    /// Cómo se ha leído y qué conviene mirar antes de guardar.
    static func explicacion(
        _ metodo: TicketLeido.Metodo, ticket: Ticket, sinFechaLeida: Bool, totalValido: Bool, hayModelo: Bool = true
    ) -> String {
        guard totalValido else { return "Escribe el total del ticket para poder guardarlo." }
        var texto: String
        switch metodo {
        case .lectorPropio:
            texto = ticket.cuadra
                ? "Leído con el lector de \(ticket.comercio): los productos suman exactamente el total."
                : "Los productos no suman el total. Revísalo."
        case .inteligencia:
            texto = "Leído con Apple Intelligence. Revisa el total y la fecha antes de guardar."
        case .basico:
            texto = hayModelo
                ? "Solo se han podido leer el total, la fecha y la tarjeta. Corrige lo que no esté bien."
                : TextosDeIA.ticketSinModelo
        }
        if sinFechaLeida { texto += " El ticket no traía fecha: se ha puesto la de hoy." }
        return texto
    }

    // MARK: Lógica

    private func leer() async {
        guard let fuente else { return }
        error = nil
        do {
            let resultado = try await ImportadorDeTickets.leer(fuente, ia: IA.actual)
            rellenar(resultado.ticket)
            leido = resultado
        } catch {
            Diagnostico.compartido.error(.importarTicket, error)
            self.error = error.localizedDescription
        }
    }

    /// Pone lo leído en los campos que se pueden corregir, y la cuenta de la tarjeta.
    private func rellenar(_ ticket: Ticket) {
        // Lo de ahora, tal como queda al terminar, es lo que no cuenta como cambio.
        defer { inicial = contenido }
        comercio = ticket.comercio
        fecha = ticket.fecha ?? .now
        sinFechaLeida = ticket.fecha == nil
        textoTotal = Formato.editable(ticket.total)
        guard cuentaID == nil else { return }
        cuentaID = AsignadorDeCuenta.cuenta(paraUltimos4: ticket.ultimos4Tarjeta, en: cuentas.map(\.nucleo))?.id
            ?? TicketsGuardados.emparejado(ticket, movimientos: pagosCercanos(a: ticket), tickets: tickets)?.cuentaID
    }

    /// Las transacciones de los días en torno a la fecha del ticket (las mismas que usa el guardado,
    /// por `TicketsGuardados.pagosCercanos`), recordadas mientras el día no cambie.
    private func pagosCercanos(a ticket: Ticket) -> [MovimientoGuardado] {
        guard let fecha = ticket.fecha else { return [] }
        let dia = Calendar.madrid.startOfDay(for: fecha)
        return memoriaDePagos.valor(firma: Firma.de(dia, vueltasAPrimerPlano)) {
            TicketsGuardados.pagosCercanos(a: ticket, en: contexto)
        }
    }

    /// Un ticket que ya está importado pide confirmación antes de guardarse otra vez.
    private func pulsarGuardar() {
        guard let ticket = corregido else { return }
        if TicketsGuardados.yaImportado(ticket, en: tickets) {
            confirmarRepetido = true
        } else {
            guardar()
        }
    }

    private func guardar() {
        guard let leido, let ticket = corregido, !guardando else { return }
        // Un segundo toque mientras la hoja se cierra no vuelve a guardar. Todos los caminos cierran.
        guardando = true
        if TicketsGuardados.guardar(ticket, leido: leido, cuentaID: cuentaID, en: contexto) != nil {
            AvisosDeControl.revisarPresupuestos(contexto: contexto)
            Hapticos.hecho()
        }
        cerrar()
    }
}
