import EconoMyCore
import SwiftData
import SwiftUI

/// Primer arranque, paso a paso como lo describe el Flujo (PRD, SEG-3): bienvenida, Face ID,
/// cuentas con su saldo, tarjetas, categorías, Apple Intelligence, copia de seguridad y el
/// Atajo de Apple Pay. Nada se guarda hasta el final: se puede volver atrás sin dejar nada a medias.
struct VistaConfiguracionInicial: View {
    typealias Paso = PasoDeConfiguracion

    @Environment(\.modelContext) private var contexto
    @AppStorage("configuracionCompletada") private var configuracionCompletada = false
    @AppStorage("bloqueoActivado") private var bloqueoActivado = true
    @AppStorage("recordatorioCopia") private var recordatorio = true
    @AppStorage("copiaConContrasena") private var conContrasena = true

    @State private var paso: Paso
    @State private var cuentas = CuentaPropuesta.iniciales
    @State private var categorias = Categoria.iniciales()
    /// Las categorías que el usuario apaga: se crean, pero ocultas.
    @State private var ocultas: Set<UUID> = []
    /// Elegir una copia de seguridad para restaurarla en vez de empezar de cero.
    @State private var eligiendoCopia = false
    @State private var mensaje: String?
    @ScaledMetric(relativeTo: .largeTitle) private var tamanoIcono: CGFloat = 72

    /// `paso` solo cambia en las capturas, para fotografiar un paso concreto.
    init(paso: Paso = .bienvenida) {
        _paso = State(initialValue: paso)
    }

    var body: some View {
        NavigationStack {
            switch paso {
            case .bienvenida: bienvenida
            case .seguridad: pasoSeguridad
            case .cuentas: pasoCuentas
            case .tarjetas: pasoTarjetas
            case .categorias: pasoCategorias
            case .inteligencia: pasoInteligencia
            case .copia: pasoCopia
            case .atajo: pasoAtajo
            }
        }
        .alert(
            "Notificaciones",
            isPresented: Binding(get: { mensaje != nil }, set: { if !$0 { mensaje = nil } })
        ) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(mensaje ?? "")
        }
    }

    // MARK: Pasos

    /// La portada va centrada si cabe; si no (letra grande, un iPhone pequeño), se desplaza.
    /// Los dos botones se quedan abajo, siempre a la vista.
    private var bienvenida: some View {
        ViewThatFits(in: .vertical) {
            portada
                .frame(maxHeight: .infinity)
            ScrollView {
                portada
                    .padding(.vertical, 24)
            }
        }
        .safeAreaInset(edge: .bottom) {
            botonesDeLaBienvenida
        }
        .restauradorDeCopias(eligiendo: $eligiendoCopia) { copia in
            // Con cuentas en la copia no hay nada más que configurar.
            if !copia.cuentas.isEmpty { configuracionCompletada = true }
        }
    }

    private var portada: some View {
        VStack(spacing: 28) {
            Image(systemName: "chart.pie.fill")
                .font(.system(size: tamanoIcono))
                .accessibilityHidden(true)
                .foregroundStyle(.tint)
            VStack(spacing: 8) {
                Text("EconoMy")
                    .font(.largeTitle.bold())
                Text("Tu dinero, en orden")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 18) {
                Ventaja(icono: "building.columns.fill", titulo: "Todo en un sitio",
                        texto: "Cuentas, gastos, ahorro e inversiones juntos.")
                Ventaja(icono: "lock.shield.fill", titulo: "Privada",
                        texto: TextosDePrivacidad.bienvenida)
                Ventaja(icono: "sparkles", titulo: "Con Apple Intelligence",
                        texto: "Clasifica tus gastos dentro del propio iPhone.")
            }
            .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity)
    }

    private var botonesDeLaBienvenida: some View {
        VStack(spacing: 12) {
            Button(action: avanzar) {
                Text("Empezar")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.principal)
            .controlSize(.large)
            .padding(.horizontal, 24)
            // Tras reinstalar la app o cambiar de iPhone: se entra con los datos de la copia.
            Button("Restaurar una copia") { eligiendoCopia = true }
                .controlSize(.large)
        }
        .padding(.top, 8)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background(.background)
    }

    private var pasoSeguridad: some View {
        pantalla("EconoMy guarda tus cuentas y lo que gastas. Con el bloqueo, solo tú puedes abrirla.") {
            Section {
                Toggle(isOn: $bloqueoActivado) {
                    Label("Bloquear con Face ID", systemImage: "faceid")
                }
            } footer: {
                Text("Se pedirá Face ID al abrir la app y al volver a ella después de un minuto. Se cambia en Ajustes.")
            }
        }
    }

    private var pasoCuentas: some View {
        pantalla(
            "Indica el banco de cada cuenta, el saldo que tiene y de qué día es ese saldo. A partir de ahí, EconoMy sigue tus transacciones.",
            puedeSeguir: ConfiguracionInicial.sonValidas(cuentas)
        ) {
            ForEach($cuentas) { $cuenta in
                Section {
                    TextField("Nombre de la cuenta", text: $cuenta.nombre)
                        .font(.headline)
                    Toggle("Usar esta cuenta", isOn: $cuenta.incluir)
                    if cuenta.incluir {
                        Picker("Tipo", selection: $cuenta.tipo) {
                            ForEach(TipoCuenta.allCases, id: \.self) { tipo in
                                Text(tipo.nombre).tag(tipo)
                            }
                        }
                        .pickerStyle(.menu)
                        if cuenta.tipo != .efectivo {
                            FilaEntidad(
                                entidad: $cuenta.entidad, tipo: cuenta.tipo,
                                usadas: cuentas.filter { $0.id != cuenta.id }.map(\.entidad))
                        }
                        TextField("Saldo, por ejemplo 1250,30", text: $cuenta.saldo)
                            .keyboardType(.numbersAndPunctuation)
                        DatePicker(
                            "Fecha del saldo", selection: $cuenta.fechaSaldo, in: Cotas.fechas.lowerBound...Date.now, displayedComponents: .date)
                    }
                }
            }
            Section {
                Button {
                    cuentas.append(CuentaPropuesta(nombre: "", entidad: "", tipo: .corriente))
                } label: {
                    Label("Añadir otra cuenta", systemImage: "plus")
                }
            } footer: {
                Text("Con la fecha de hoy, pon el saldo que ves ahora en el banco. Con otra fecha, el saldo con el que la cuenta cerró ese día.")
            }
        }
    }

    private var pasoTarjetas: some View {
        pantalla(
            "El nombre de cada tarjeta, tal como aparece en la app Cartera, asigna a su cuenta los pagos con Apple Pay; los 4 últimos dígitos, los tickets. Si una cuenta no tiene tarjeta, déjala en blanco.",
            puedeSeguir: ConfiguracionInicial.tarjetasValidas(cuentas)
        ) {
            if ConfiguracionInicial.conTarjeta(cuentas).isEmpty {
                Section {
                    Text("Ninguna de tus cuentas lleva tarjeta.")
                        .foregroundStyle(.secondary)
                }
            }
            ForEach($cuentas) { $cuenta in
                if cuenta.incluir && cuenta.tipo != .efectivo {
                    Section {
                        TextField("Nombre de la tarjeta en Cartera", text: $cuenta.tarjeta)
                        TextField("4 últimos dígitos", text: $cuenta.ultimos4)
                            .keyboardType(.numberPad)
                            .onChange(of: cuenta.ultimos4) { _, nuevo in
                                let limpio = String(nuevo.filter(\.isNumber).prefix(4))
                                if limpio != nuevo { cuenta.ultimos4 = limpio }
                            }
                    } header: {
                        Text(cuenta.nombre.limpio)
                    } footer: {
                        if !ConfiguracionInicial.tarjetasValidas([cuenta]) {
                            Text("Son los 4 últimos dígitos de la tarjeta.")
                        }
                    }
                }
            }
            Section {
                Text("Más tarjetas, o cambiarlas, en Ajustes → Cuentas y tarjetas.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var pasoCategorias: some View {
        pantalla(
            "Con estas categorías se clasifican tus gastos y tus ingresos. Apaga las que no vayas a usar: se ocultan, no se borran. Se cambian en Ajustes → Categorías.",
            puedeSeguir: ConfiguracionInicial.quedanCategorias(categorias, ocultas: ocultas)
        ) {
            seccionDeCategorias("Gastos", categorias.filter { $0.grupo != .ingresos })
            seccionDeCategorias("Ingresos", categorias.filter { $0.grupo == .ingresos })
            if !ConfiguracionInicial.quedanCategorias(categorias, ocultas: ocultas) {
                Section {
                    Text("Deja al menos una categoría de gastos y una de ingresos.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var pasoInteligencia: some View {
        pantalla("EconoMy usa Apple Intelligence, dentro del iPhone, para entender lo que escribes y clasificar tus gastos. Sin ella funciona igual.") {
            SeccionesDeAppleIntelligence(estado: EstadoDeIA.actual)
        }
    }

    private var pasoCopia: some View {
        pantalla(TextosDePrivacidad.consejoDeCopia, alSeguir: seguirTrasLaCopia) {
            Section {
                Toggle("Recordármelo cada semana", isOn: $recordatorio)
            } footer: {
                Text("Una notificación a la semana de la última copia.")
            }
            Section {
                Toggle("Proteger con contraseña", isOn: $conContrasena)
            } footer: {
                Text("La copia es un archivo que guardas donde quieras con la app Archivos: en iCloud Drive o en el iPhone. Con contraseña va cifrado y solo tú puedes leerlo. La primera se hace en Ajustes → Copia de seguridad, cuando ya tengas datos.")
            }
        }
    }

    private var pasoAtajo: some View {
        pantalla("Con una automatización de Atajos, cada pago con Apple Pay en una tienda se apunta solo. Puedes crearla ahora o más adelante: la guía queda en Ajustes → Apple Pay automático.") {
            Section("Pasos") {
                PasosDelAtajo()
            }
            Section {
                Text("Pulsa «Terminar» para entrar en EconoMy con tus cuentas.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Piezas

    /// Un paso: su lugar en el recorrido, una explicación y, en la barra, «Atrás» y
    /// «Siguiente» (en el último, «Terminar»), siempre en el mismo sitio.
    private func pantalla<Contenido: View>(
        _ explicacion: String, puedeSeguir: Bool = true, alSeguir: (() -> Void)? = nil,
        @ViewBuilder _ contenido: () -> Contenido
    ) -> some View {
        Form {
            Section {
                Text(explicacion)
                    .foregroundStyle(.secondary)
            } header: {
                Text(paso.lugar ?? "")
            }
            contenido()
        }
        .listoEnElTeclado()
        .navigationTitle(paso.titulo)
        .tituloDePantalla()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Atrás", action: retroceder)
            }
            ToolbarItem(placement: .confirmationAction) {
                if paso.siguiente == nil {
                    Button("Terminar", action: finalizar)
                } else {
                    Button("Siguiente", action: alSeguir ?? avanzar)
                        .disabled(!puedeSeguir)
                }
            }
        }
    }

    private func seccionDeCategorias(_ titulo: String, _ lista: [Categoria]) -> some View {
        Section(titulo) {
            ForEach(lista) { categoria in
                Toggle(isOn: seUsa(categoria.id)) {
                    HStack(spacing: 12) {
                        IconoCategoria(icono: categoria.icono, color: categoria.color)
                        Text(categoria.nombre)
                    }
                }
            }
        }
    }

    private func seUsa(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { !ocultas.contains(id) },
            set: { usar in
                if usar { ocultas.remove(id) } else { ocultas.insert(id) }
            })
    }

    // MARK: Lógica

    private func avanzar() {
        guard let siguiente = paso.siguiente else { return }
        withAnimation { paso = siguiente }
    }

    private func retroceder() {
        guard let anterior = paso.anterior else { return }
        withAnimation { paso = anterior }
    }

    /// Con el recordatorio encendido, iOS pregunta ahora si EconoMy puede avisar. Si no deja,
    /// el interruptor no se queda encendido en falso: se apaga y se dice por qué.
    private func seguirTrasLaCopia() {
        guard recordatorio else {
            Recordatorios.cancelarCopia()
            avanzar()
            return
        }
        Task {
            if await Recordatorios.programarCopia(desde: .now) {
                avanzar()
            } else {
                recordatorio = false
                mensaje = Avisos.sinPermiso
            }
        }
    }

    /// Guarda las cuentas y las categorías y entra en Inicio. Si no se puede guardar, la app
    /// lo dice y la configuración sigue abierta, con todo lo escrito.
    private func finalizar() {
        guard ConfiguracionInicial.crear(
            cuentas: cuentas, categorias: categorias, ocultas: ocultas, ahora: .now, en: contexto)
        else { return }
        configuracionCompletada = true
    }
}

private struct Ventaja: View {
    let icono: String
    let titulo: String
    let texto: String

    /// El hueco del icono crece con la letra: con una letra grande el icono no se corta.
    @ScaledMetric(relativeTo: .title2) private var anchoDelIcono: CGFloat = 36

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icono)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: anchoDelIcono)
                // Es decorativo: el título y el texto de al lado dicen lo mismo.
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo)
                    .font(.headline)
                Text(texto)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
