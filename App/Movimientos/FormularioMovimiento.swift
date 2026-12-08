import EconoMyCore
import SwiftData
import SwiftUI

/// Alta y edición de un movimiento (PRD, CAP-2, CAP-3, CAT-2 y MOV-3): un gasto, un ingreso o
/// un traspaso entre dos cuentas tuyas (CAP-6).
struct FormularioMovimiento: View {
    let movimiento: MovimientoGuardado?

    enum Tipo: Hashable {
        case gasto, ingreso, traspaso
    }

    @Environment(\.dismiss) private var cerrar
    @Environment(\.modelContext) private var contexto
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @Query private var reglas: [ReglaGuardada]
    @Query private var tickets: [TicketGuardado]
    @AppStorage("ultimaCuentaID") private var ultimaCuentaID = ""

    @State private var textoImporte = ""
    @State private var tipo = Tipo.gasto
    @State private var fecha = Date.now
    @State private var cuentaID: UUID?
    /// En un traspaso, la cuenta a la que llega el dinero (`cuentaID` es de la que sale).
    @State private var destinoID: UUID?
    /// Al editar un traspaso apuntado a mano: sus dos lados, que se cambian y se borran juntos.
    @State private var ladosDelTraspaso: Set<UUID> = []
    @State private var traspasoPorBorrar: Set<UUID> = []
    /// El otro lado, si la transacción va enlazada como traspaso por una importación.
    @State private var parejaDeTraspaso: MovimientoGuardado?
    @State private var confirmarNoEsTraspaso = false
    @State private var categoriaID: UUID?
    @State private var comercio = ""
    @State private var nota = ""
    @State private var aportante: Aportante?
    @State private var confirmarBorrado = false
    /// Lo que se borra cuando esta hoja ya se ha cerrado.
    @State private var porBorrar: Borrable?
    @State private var preguntarRegla = false
    @State private var frase = ""
    @State private var interpretando = false
    @State private var avisoIA: String?
    @State private var rellenadoConIA = false
    /// Categoría que puso una regla al escribir el comercio. Mientras el usuario no elija
    /// otra, la regla puede seguir cambiándola.
    @State private var categoriaDeRegla: UUID?
    @FocusState private var importeEnfocado: Bool
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDelFormulario?
    @State private var confirmarDescarte = false
    /// Se pone al guardar y no se quita: todos los caminos del guardado cierran la hoja, y un segundo
    /// toque que llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false
    /// Pide el segundo intento de foco (400 ms después), que vive en un `.task` para cancelarse con la hoja.
    @State private var reintentarFoco = false

    static let preguntaAlDescartarNueva = "¿Descartar esta transacción?"
    static let preguntaAlDescartarCambios = "¿Descartar los cambios?"

    private var contenido: ContenidoDelFormulario {
        ContenidoDelFormulario(
            importe: textoImporte, tipo: tipo, fecha: fecha, cuentaID: cuentaID, destinoID: destinoID,
            categoriaID: categoriaID, comercio: comercio, nota: nota, aportante: aportante, frase: frase)
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        inicial.map { $0.haCambiado(a: contenido) } ?? false
    }

    private let categoriaOriginal: UUID?
    private let ia = IA.actual

    init(movimiento: MovimientoGuardado?) {
        self.movimiento = movimiento
        categoriaOriginal = movimiento?.categoriaID
        if let movimiento {
            _textoImporte = State(initialValue: Formato.editable(abs(movimiento.importe)))
            _tipo = State(initialValue: movimiento.importe < 0 ? .gasto : .ingreso)
            _fecha = State(initialValue: movimiento.fecha)
            _cuentaID = State(initialValue: movimiento.cuentaID)
            _categoriaID = State(initialValue: movimiento.categoriaID)
            _comercio = State(initialValue: movimiento.comercio.isEmpty ? movimiento.conceptoOriginal : movimiento.comercio)
            _nota = State(initialValue: movimiento.nota)
            _aportante = State(initialValue: movimiento.aportante)
        }
    }

    private var esGasto: Bool { tipo == .gasto }

    /// Los ingresos de una cuenta compartida pueden ser aportaciones de uno de los dos.
    private var esAportacionPosible: Bool {
        tipo == .ingreso && cuentas.first { $0.id == cuentaID }?.compartida == true
    }

    /// `true` si se está editando un traspaso apuntado a mano.
    private var editaTraspaso: Bool { !ladosDelTraspaso.isEmpty }

    /// Las cuentas que se ofrecen en un traspaso: las tuyas sin archivar y las dos que ya tenga.
    private var cuentasDeTraspaso: [CuentaGuardada] {
        cuentas.filter { (!$0.compartida && !$0.archivada) || $0.id == cuentaID || $0.id == destinoID }
    }

    /// Por qué no se puede guardar el traspaso tal como está; `nil` si se puede.
    private var problemaDeTraspaso: String? {
        guard Traspasos.cuentasPosibles(cuentas).count >= 2 || editaTraspaso else {
            return "Para apuntar un traspaso necesitas dos cuentas tuyas. Añade otra en Ajustes → Cuentas y tarjetas."
        }
        guard let origen = cuentas.first(where: { $0.id == cuentaID }),
              let destino = cuentas.first(where: { $0.id == destinoID }) else {
            return "Elige de qué cuenta sale y a cuál llega."
        }
        guard let importe = importeValido else { return nil }
        return Transferencias.problema(importe: importe, origen: origen.nucleo, destino: destino.nucleo)?.texto
    }

    /// `true` si va enlazada como traspaso sin haberlo apuntado el usuario: se puede soltar.
    private var esTraspasoEncontrado: Bool {
        movimiento?.transferenciaPar != nil && !editaTraspaso
    }

    /// Con qué va enlazada, para que se pueda decidir si de verdad es un traspaso.
    private var textoDelEnlace: String {
        guard let pareja = parejaDeTraspaso else {
            return "Está marcada como traspaso entre tus cuentas: no cuenta como gasto ni como ingreso."
        }
        let cuenta = cuentas.first { $0.id == pareja.cuentaID }?.nombre
        let donde = cuenta.map { " de \($0)" } ?? ""
        return "Va enlazada con «\(pareja.titulo)»\(donde), del \(Formato.diaYMes(pareja.fecha)). "
            + "Entre las dos no cuentan como gasto ni como ingreso."
    }

    private var sePuedeGuardar: Bool {
        guard importeValido != nil else { return false }
        return tipo != .traspaso || problemaDeTraspaso == nil
    }

    private var titulo: String {
        if editaTraspaso { return "Editar traspaso" }
        if movimiento != nil { return "Editar transacción" }
        return tipo == .traspaso ? "Nuevo traspaso" : "Nueva transacción"
    }

    /// Importe positivo, redondeado a céntimos, o nil si no es válido.
    private var importeValido: Decimal? {
        guard let valor = LectorDeImportes.tecleado(textoImporte) else { return nil }
        let redondeado = Dinero.redondear(abs(valor))
        return redondeado > 0 ? redondeado : nil
    }

    private var nombreCategoria: String {
        categorias.first { $0.id == categoriaID }?.nombre ?? ""
    }

    var body: some View {
        let deGasto = categorias.filter { !$0.esIngreso && !$0.oculta }
        let deIngreso = categorias.filter { $0.esIngreso && !$0.oculta }

        NavigationStack {
            Form {
                Section {
                    // Un traspaso ya apuntado no se convierte en gasto ni en ingreso: se borra.
                    if !editaTraspaso {
                        Picker("Tipo", selection: $tipo) {
                            Text("Gasto").tag(Tipo.gasto)
                            Text("Ingreso").tag(Tipo.ingreso)
                            // Convertir un gasto ya guardado en traspaso no se ofrece: le faltaría el otro lado.
                            if movimiento == nil {
                                Text("Traspaso").tag(Tipo.traspaso)
                            }
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                    }
                }
                // Con el selector aparte, la tarjeta del importe tiene las cuatro esquinas redondeadas.
                .listSectionSpacing(8)

                Section {
                    TextField("0,00 €", text: $textoImporte)
                        .keyboardType(.decimalPad)
                        .font(.largeTitle.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .focused($importeEnfocado)
                        // Sin esto VoiceOver lee el ejemplo: «0,00 €, campo de texto».
                        .accessibilityLabel("Importe")
                        .accessibilityIdentifier("importe")
                }

                if tipo == .traspaso {
                    seccionesDeTraspaso
                } else {
                    seccionesDeGastoOIngreso(deGasto: deGasto, deIngreso: deIngreso)
                }

                Section("Nota") {
                    TextField("Opcional", text: $nota, axis: .vertical)
                        // Sin esto VoiceOver solo lee el marcador: «Opcional, campo de texto».
                        .accessibilityLabel("Nota")
                }

                // Debajo de lo demás: lo primero que se ve y se toca es el importe.
                if movimiento == nil && tipo != .traspaso {
                    Section {
                        TextField("Por ejemplo: 45 € cena con amigos ayer", text: $frase, axis: .vertical)
                            // Sin esto VoiceOver lee el ejemplo en vez de decir para qué es el campo.
                            .accessibilityLabel("Describe la transacción")
                        Button {
                            Task { await interpretar() }
                        } label: {
                            Label(
                                interpretando ? "Interpretando…" : (ia.disponible ? "Rellenar con Apple Intelligence" : "Rellenar"),
                                systemImage: ia.disponible ? "sparkles" : "text.badge.checkmark")
                            // Sin frase el botón está desactivado, y aun así salía con el texto en
                            // negro y el icono en verde, como una fila cualquiera. El color se pide
                            // a mano: gris desactivado, de acento cuando se puede tocar.
                            .foregroundStyle(frase.limpio.isEmpty || interpretando ? Color.secondary : Color.accentColor)
                        }
                        .disabled(frase.limpio.isEmpty || interpretando)
                        if let avisoIA {
                            Text(avisoIA)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("O escríbelo con tus palabras")
                    } footer: {
                        Text(ia.disponible
                            ? "Se interpreta dentro del iPhone. Revisa los datos antes de guardar."
                            : TextosDeIA.fraseSinModelo)
                    }
                }

                if esTraspasoEncontrado {
                    Section {
                        Button("No es un traspaso") { confirmarNoEsTraspaso = true }
                    } header: {
                        Text("Traspaso entre tus cuentas")
                    } footer: {
                        Text(textoDelEnlace)
                    }
                }

                if movimiento != nil {
                    Section {
                        Button(editaTraspaso ? "Borrar traspaso" : "Borrar transacción", role: .destructive) {
                            confirmarBorrado = true
                        }
                    }
                }
            }
            .listoEnElTeclado()
            .navigationTitle(titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        if hayCambios { confirmarDescarte = true } else { cerrar() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(movimiento?.estado == .porRevisar ? "Confirmar" : "Guardar", action: pulsarGuardar)
                        .disabled(!sePuedeGuardar)
                }
            }
            // Con algo escrito, la hoja no se cierra al deslizarla: se cierra con «Cancelar»,
            // que pregunta antes de perderlo.
            .interactiveDismissDisabled(hayCambios)
            .confirmationDialog(
                movimiento == nil ? Self.preguntaAlDescartarNueva : Self.preguntaAlDescartarCambios,
                isPresented: $confirmarDescarte, titleVisibility: .visible
            ) {
                Button(movimiento == nil ? "Descartar" : "Descartar los cambios", role: .destructive) { cerrar() }
                Button("Seguir editando", role: .cancel) {}
            }
            .confirmationDialog(
                editaTraspaso ? "¿Borrar el traspaso?" : "¿Borrar «\(movimiento?.titulo ?? "")»?",
                isPresented: $confirmarBorrado, titleVisibility: .visible
            ) {
                Button(editaTraspaso ? "Borrar traspaso" : "Borrar transacción", role: .destructive) {
                    if editaTraspaso {
                        traspasoPorBorrar = ladosDelTraspaso
                    } else if let movimiento {
                        porBorrar = .movimiento(movimiento.id)
                    }
                    cerrar()
                }
            } message: {
                Text(editaTraspaso ? "Se borran sus dos lados: la salida de una cuenta y la entrada en la otra. No podrás recuperarlo."
                     : "No podrás recuperarla.")
            }
            .confirmationDialog("¿No es un traspaso?", isPresented: $confirmarNoEsTraspaso, titleVisibility: .visible) {
                Button("No es un traspaso", action: soltarTraspaso)
            } message: {
                Text("Las dos transacciones volverán a contar como gasto y como ingreso, y no se volverán a enlazar entre sí.")
            }
            .borraAlSalir(porBorrar)
            .onDisappear {
                // Con la hoja ya cerrada, como cualquier otro borrado.
                if !traspasoPorBorrar.isEmpty { Borrador.borrar(movimientos: traspasoPorBorrar, en: contexto) }
            }
            .confirmationDialog(
                "¿Usar «\(nombreCategoria)» siempre para «\(NormalizadorDeComercios.limpiar(comercio))»?",
                isPresented: $preguntarRegla,
                titleVisibility: .visible
            ) {
                Button("Siempre") { guardar(regla: .soloFuturos) }
                Button("Siempre, y también en los anteriores") { guardar(regla: .tambienAnteriores) }
                Button("Solo en esta transacción") { guardar(regla: .ninguna) }
            }
            .onChange(of: comercio) { _, nuevo in
                sugerirPorRegla(nuevo)
            }
            .onChange(of: tipo) { _, nuevo in
                // Al editar un traspaso, sus cuentas son las que tiene: no se tocan.
                if nuevo == .traspaso && !editaTraspaso { prepararTraspaso() }
            }
            .onAppear(perform: alAparecer)
            .task(id: reintentarFoco) {
                guard reintentarFoco else { return }
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                if !importeEnfocado, !hayCambios { importeEnfocado = true }
            }
        }
    }

    // MARK: Secciones

    @ViewBuilder
    private var seccionesDeTraspaso: some View {
        Section {
            Picker("De", selection: $cuentaID) {
                ForEach(cuentasDeTraspaso) { cuenta in
                    Text(cuenta.nombre).tag(Optional(cuenta.id))
                }
            }
            Picker("A", selection: $destinoID) {
                ForEach(cuentasDeTraspaso) { cuenta in
                    Text(cuenta.nombre).tag(Optional(cuenta.id))
                }
            }
            DatePicker("Fecha", selection: $fecha, in: Cotas.fechas, displayedComponents: .date)
        } footer: {
            Text(problemaDeTraspaso
                 ?? "Un traspaso no cuenta como gasto ni como ingreso: solo pasa el dinero de una cuenta tuya a otra.")
        }
    }

    @ViewBuilder
    private func seccionesDeGastoOIngreso(deGasto: [CategoriaGuardada], deIngreso: [CategoriaGuardada]) -> some View {
                Section {
                    TextField("Comercio o concepto", text: $comercio)
                    DatePicker("Fecha", selection: $fecha, in: Cotas.fechas, displayedComponents: .date)
                }

                Section {
                    Picker("Cuenta", selection: $cuentaID) {
                        Text("Sin cuenta").tag(UUID?.none)
                        ForEach(cuentas.filter { !$0.archivada || $0.id == cuentaID }) { cuenta in
                            Text(cuenta.nombre).tag(Optional(cuenta.id))
                        }
                    }
                    Picker("Categoría", selection: $categoriaID) {
                        Text("Sin categoría").tag(UUID?.none)
                        if esGasto {
                            ForEach(deGasto) { categoria in
                                Label(categoria.nombre, systemImage: categoria.icono).tag(Optional(categoria.id))
                            }
                        } else {
                            Section("Ingresos") {
                                ForEach(deIngreso) { categoria in
                                    Label(categoria.nombre, systemImage: categoria.icono).tag(Optional(categoria.id))
                                }
                            }
                            Section("Devolución de un gasto") {
                                ForEach(deGasto) { categoria in
                                    Label(categoria.nombre, systemImage: categoria.icono).tag(Optional(categoria.id))
                                }
                            }
                        }
                    }
                } footer: {
                    if let origen = movimiento?.origenCategoria, categoriaID == categoriaOriginal, categoriaID != nil {
                        Text(origen == .ia ? "Categoría sugerida por Apple Intelligence." : origen == .regla ? "Categoría puesta por una de tus reglas." : "")
                    }
                }

                if esAportacionPosible {
                    Section {
                        Picker("Aportación de", selection: $aportante) {
                            Text("No es una aportación").tag(Aportante?.none)
                            Text("Ti").tag(Optional(Aportante.yo))
                            Text("Tu pareja").tag(Optional(Aportante.pareja))
                        }
                    } footer: {
                        Text("Las aportaciones de cada uno deciden cómo se reparten los gastos de la cuenta compartida.")
                    }
                }

                if let movimiento, let adjunto = tickets.first(where: { $0.movimientoID == movimiento.id }) {
                    Section("Ticket") {
                        NavigationLink {
                            VistaTicket(guardado: adjunto)
                        } label: {
                            Label("\(Plural.de(adjunto.ticket?.lineas.count ?? 0, "producto", "productos")) de \(adjunto.comercio)", systemImage: "doc.text")
                        }
                    }
                }

    }

    // MARK: Lógica

    private func alAparecer() {
        // La hoja vuelve a aparecer al volver del ticket: lo de partida se apunta una vez.
        defer { if inicial == nil { inicial = contenido } }
        if let movimiento {
            // Un lado de un traspaso apuntado a mano abre el traspaso entero.
            if let lados = Traspasos.lados(de: movimiento, en: contexto) {
                ladosDelTraspaso = [lados.salida.id, lados.entrada.id]
                tipo = .traspaso
                cuentaID = lados.salida.cuentaID
                destinoID = lados.entrada.cuentaID
            } else {
                parejaDeTraspaso = Traspasos.pareja(de: movimiento, en: contexto)
            }
            return
        }
        if cuentaID == nil {
            cuentaID = cuentas.first { $0.id.uuidString == ultimaCuentaID }?.id ?? cuentas.first?.id
        }
        // El importe es lo primero que se escribe, con o sin Apple Intelligence.
        // (Al fotografiar las pantallas, no: el teclado taparía el formulario.)
        if inicial == nil, !ModoArranque.actual.esCapturas {
            importeEnfocado = true
            // El foco pedido mientras la hoja aún se está presentando a veces se pierde: se
            // vuelve a pedir un momento después, si todavía no se ha escrito nada.
            reintentarFoco = true
        }
    }

    /// Al pasar a «Traspaso»: la cuenta de salida tiene que ser tuya, y la de llegada, otra.
    private func prepararTraspaso() {
        let posibles = Traspasos.cuentasPosibles(cuentas)
        if !posibles.contains(where: { $0.id == cuentaID }) {
            cuentaID = posibles.first?.id
        }
        if destinoID == nil || destinoID == cuentaID || !posibles.contains(where: { $0.id == destinoID }) {
            destinoID = posibles.first { $0.id != cuentaID }?.id
        }
    }

    /// Al escribir el comercio, si hay una regla y la categoría no la ha elegido el usuario, se pone sola.
    private func sugerirPorRegla(_ texto: String) {
        guard movimiento == nil, categoriaID == nil || categoriaID == categoriaDeRegla else { return }
        guard let regla = MotorDeReglas.regla(para: texto, en: reglas.map(\.nucleo)) else { return }
        categoriaDeRegla = regla.categoriaID
        categoriaID = regla.categoriaID
    }

    private func interpretar() async {
        interpretando = true
        avisoIA = nil
        defer { interpretando = false }

        // Con Apple Intelligence o, si no está o no responde, con las reglas.
        let borrador = await ApuntePorFrase.leer(
            frase, categorias: categorias.filter { !$0.oculta }.map(\.nombre),
            cuentas: cuentas.filter { !$0.archivada }.map(\.nombre), ia: ia).borrador
        if let importe = borrador.importe {
            textoImporte = Formato.editable(importe)
        } else {
            avisoIA = "La frase no dice el importe: escríbelo arriba."
            importeEnfocado = true
        }
        tipo = borrador.esIngreso ? .ingreso : .gasto
        fecha = borrador.fecha
        if !borrador.comercio.isEmpty { comercio = borrador.comercio }
        if let nombre = borrador.categoria, let categoria = categorias.first(where: { $0.nombre == nombre }) {
            categoriaID = categoria.id
        }
        if let nombre = borrador.cuenta, let cuenta = cuentas.first(where: { $0.nombre == nombre }) {
            cuentaID = cuenta.id
        }
        rellenadoConIA = true
    }

    private enum Aprendizaje {
        case ninguna, soloFuturos, tambienAnteriores
    }

    /// Si se ha corregido la categoría de un movimiento existente, pregunta antes si crear una regla.
    private func pulsarGuardar() {
        if tipo == .traspaso {
            guardarTraspaso()
            return
        }
        let corregida = movimiento != nil && categoriaID != categoriaOriginal && categoriaID != nil
        if corregida && !comercio.limpio.isEmpty && esGasto {
            preguntarRegla = true
        } else {
            guardar(regla: .ninguna)
        }
    }

    /// «No es un traspaso»: se suelta ya, sin esperar a «Guardar», y se cierra la ficha.
    private func soltarTraspaso() {
        guard let movimiento else { return }
        if Traspasos.descartar(movimiento, en: contexto) {
            // Vuelven a ser un gasto y un ingreso: les toca categoría y cuentan en los presupuestos.
            Task {
                await Categorizador.categorizarPendientes(contexto: contexto, ia: IA.actual)
                AvisosDeControl.revisarPresupuestos(contexto: contexto)
            }
        }
        cerrar()
    }

    private func guardarTraspaso() {
        guard let importe = importeValido,
              let origen = cuentas.first(where: { $0.id == cuentaID })?.nucleo,
              let destino = cuentas.first(where: { $0.id == destinoID })?.nucleo else { return }
        guard !guardando else { return }
        guardando = true
        if let movimiento, let lados = Traspasos.lados(de: movimiento, en: contexto) {
            Traspasos.cambiar(
                lados, importe: importe, fecha: fecha, origen: origen, destino: destino, nota: nota.limpio, en: contexto)
        } else {
            Traspasos.apuntar(
                importe: importe, fecha: fecha, origen: origen, destino: destino, nota: nota.limpio, en: contexto)
        }
        ultimaCuentaID = origen.id.uuidString
        Hapticos.hecho()
        cerrar()
    }

    private func guardar(regla: Aprendizaje) {
        guard let importe = importeValido else { return }
        guard !guardando else { return }
        guardando = true
        let firmado = esGasto ? -importe : importe
        let titulo = comercio.limpio
        let origenCategoria: OrigenCategoria? = categoriaID == nil ? nil
            : categoriaID == categoriaOriginal ? movimiento?.origenCategoria
            : categoriaID == categoriaDeRegla ? .regla
            : .usuario

        if let movimiento {
            movimiento.importe = firmado
            movimiento.fecha = fecha
            movimiento.comercio = titulo
            movimiento.nota = nota.limpio
            movimiento.cuentaID = cuentaID
            movimiento.categoriaID = categoriaID
            movimiento.origenCategoria = origenCategoria
            movimiento.aportante = esAportacionPosible ? aportante : nil
            movimiento.estado = .confirmado
        } else {
            contexto.insert(MovimientoGuardado(Movimiento(
                fecha: fecha, importe: firmado, conceptoOriginal: rellenadoConIA ? frase.limpio : "",
                comercio: titulo, nota: nota.limpio, origen: rellenadoConIA ? .texto : .manual,
                estado: .confirmado, cuentaID: cuentaID, categoriaID: categoriaID,
                origenCategoria: origenCategoria, aportante: esAportacionPosible ? aportante : nil)))
        }
        // Si no se ha guardado, ya está deshecho y avisado: no se aprende nada de un cambio que no existe.
        guard contexto.guardar() else {
            cerrar()
            return
        }

        if regla != .ninguna, let categoriaID {
            Categorizador.aprender(
                comercio: titulo, categoriaID: categoriaID,
                aplicarAAnteriores: regla == .tambienAnteriores, contexto: contexto)
        }
        if let cuentaID { ultimaCuentaID = cuentaID.uuidString }
        AvisosDeControl.revisarPresupuestos(contexto: contexto)
        Hapticos.hecho()
        cerrar()
    }
}
