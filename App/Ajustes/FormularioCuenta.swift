import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario de una cuenta, para saber si ha cambiado.
private struct ContenidoDeCuenta: Equatable {
    var nombre: String
    var entidad: String
    var iban: String
    var tipo: TipoCuenta
    var saldo: String
    var fechaSaldo: Date
    var nombresDeTarjetas: [String]
    var ultimos4DeTarjetas: [String]
    var archivada: Bool
    var compartida: Bool
    var repartoFijo: Bool
    var porcentaje: String
}

struct FormularioCuenta: View {
    let cuenta: CuentaGuardada?
    /// Si debajo hay una ficha de esta cuenta, es ella la que la borra, cuando ya ha salido.
    var alBorrar: ((Borrable) -> Void)?

    @Environment(\.dismiss) private var cerrar
    @Environment(\.modelContext) private var contexto
    @Environment(\.dynamicTypeSize) private var tamanoLetra
    @Query private var movimientos: [MovimientoGuardado]
    @Query private var todas: [CuentaGuardada]

    @State private var nombre = ""
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false
    @State private var entidad = ""
    @State private var iban = ""
    @State private var tipo: TipoCuenta = .corriente
    @State private var textoSaldo = ""
    @State private var fechaSaldo = Date.now
    @State private var tarjetas: [TarjetaEditable] = []
    @State private var archivada = false
    @State private var confirmarBorrado = false
    @State private var preguntaDeBorrado: PreguntaDeBorrado?
    /// Lo que se borra cuando esta hoja ya se ha cerrado.
    @State private var porBorrar: Borrable?
    @State private var motivoDeNoBorrar: String?
    @State private var compartida = false
    @State private var repartoFijo = false
    @State private var textoPorcentaje = "50"
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDeCuenta?
    @State private var descartando = false
    /// Los anchos de los campos cortos crecen con la letra: con un tamaño de accesibilidad no se cortan.
    @ScaledMetric(relativeTo: .body) private var anchoDeUltimos4: CGFloat = 90
    @ScaledMetric(relativeTo: .body) private var anchoDelPorcentaje: CGFloat = 70

    init(cuenta: CuentaGuardada?, alBorrar: ((Borrable) -> Void)? = nil) {
        self.cuenta = cuenta
        self.alBorrar = alBorrar
        // Solo las transacciones de esta cuenta (ninguna, si es nueva).
        _movimientos = Query(filter: Consultas.deLaCuenta(cuenta?.id ?? Consultas.cuentaQueNoExiste))
        if let cuenta {
            _nombre = State(initialValue: cuenta.nombre)
            _entidad = State(initialValue: cuenta.entidad)
            _iban = State(initialValue: cuenta.iban)
            _tipo = State(initialValue: cuenta.tipo)
            _textoSaldo = State(initialValue: Formato.editable(cuenta.saldoInicial))
            _fechaSaldo = State(initialValue: cuenta.fechaSaldoInicial)
            _tarjetas = State(initialValue: cuenta.tarjetas.map { TarjetaEditable(nombre: $0.nombre, ultimos4: $0.ultimos4) })
            _archivada = State(initialValue: cuenta.archivada)
            _compartida = State(initialValue: cuenta.compartida)
            _repartoFijo = State(initialValue: cuenta.porcentajePropio != nil)
            if let porcentaje = cuenta.porcentajePropio {
                _textoPorcentaje = State(initialValue: Formato.editable(porcentaje * 100))
            }
        }
    }

    private var contenido: ContenidoDeCuenta {
        ContenidoDeCuenta(
            nombre: nombre.limpio, entidad: entidad.limpio, iban: iban.limpio, tipo: tipo, saldo: textoSaldo.limpio,
            fechaSaldo: fechaSaldo, nombresDeTarjetas: tarjetas.map { $0.nombre.limpio },
            ultimos4DeTarjetas: tarjetas.map { $0.ultimos4.limpio }, archivada: archivada, compartida: compartida,
            repartoFijo: repartoFijo, porcentaje: textoPorcentaje.limpio
        )
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    /// Parte propia como fracción (55 → 0,55), o nil si no es válida.
    private var porcentaje: Decimal? {
        guard let valor = LectorDeImportes.tecleado(textoPorcentaje), valor >= 0, valor <= 100 else { return nil }
        return valor / 100
    }

    private var saldo: Decimal? {
        textoSaldo.limpio.isEmpty ? 0 : LectorDeImportes.tecleado(textoSaldo)
    }

    private var entidadesDeOtrasCuentas: [String] {
        todas.filter { $0.id != cuenta?.id }.map(\.entidad)
    }

    /// Lo que se guarda: el efectivo, sin entidad.
    private var entidadGuardada: String {
        tipo == .efectivo ? "" : entidad.limpio
    }

    private var ibanGuardado: String {
        tipo == .efectivo ? "" : iban.limpio.uppercased()
    }

    private var tieneMovimientos: Bool {
        guard let cuenta else { return false }
        return movimientos.contains { $0.cuentaID == cuenta.id }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre", text: $nombre)
                    Picker("Tipo", selection: $tipo) {
                        ForEach(TipoCuenta.allCases, id: \.self) { tipo in
                            Text(tipo.nombre).tag(tipo)
                        }
                    }
                    .pickerStyle(.menu)
                    // El efectivo no tiene banco.
                    if tipo != .efectivo {
                        FilaEntidad(entidad: $entidad, tipo: tipo, usadas: entidadesDeOtrasCuentas)
                        TextField("IBAN o número de cuenta", text: $iban)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                    }
                } footer: {
                    if tipo != .efectivo {
                        Text("El IBAN es opcional. Con él, un extracto que trae varias cuentas se reparte solo: cada una va a la suya.")
                    }
                }

                Section {
                    TextField("Saldo", text: $textoSaldo)
                        .keyboardType(.numbersAndPunctuation)
                    DatePicker("Fecha del saldo", selection: $fechaSaldo, in: Cotas.fechas.lowerBound...Date.now, displayedComponents: .date)
                        .environment(\.locale, Formato.es)
                } header: {
                    Text("Saldo de partida")
                } footer: {
                    Text(tipo == .prestamo
                         ? "En un préstamo, escribe la deuda en negativo, por ejemplo -4000."
                         : "Con la fecha de hoy, el saldo que ves ahora en el banco: lo que apuntes desde este momento lo moverá. Con otra fecha, el saldo con el que la cuenta cerró ese día.")
                }

                Section {
                    ForEach($tarjetas) { $tarjeta in
                        // Con letra de accesibilidad, uno debajo del otro: el nombre necesita todo el ancho.
                        let disposicion = tamanoLetra.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                            : AnyLayout(HStackLayout())
                        disposicion {
                            TextField("Nombre en Cartera", text: $tarjeta.nombre)
                            TextField("Últimos 4", text: $tarjeta.ultimos4)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(tamanoLetra.isAccessibilitySize ? .leading : .trailing)
                                .frame(width: tamanoLetra.isAccessibilitySize ? nil : anchoDeUltimos4)
                                .accessibilityLabel("Últimos 4 dígitos de la tarjeta")
                                .onChange(of: tarjeta.ultimos4) { _, nuevo in
                                    let limpio = String(nuevo.filter(\.isNumber).prefix(4))
                                    if limpio != nuevo { tarjeta.ultimos4 = limpio }
                                }
                        }
                    }
                    .onDelete { tarjetas.remove(atOffsets: $0) }
                    Button {
                        tarjetas.append(TarjetaEditable(nombre: ""))
                    } label: {
                        Label("Añadir tarjeta", systemImage: "plus")
                    }
                } header: {
                    Text("Tarjetas")
                } footer: {
                    Text("Con el nombre exacto que aparece en la app Cartera, los pagos con Apple Pay van a esta cuenta. Con los 4 últimos dígitos, también los tickets.")
                }

                Section {
                    Toggle("Cuenta compartida con tu pareja", isOn: $compartida)
                    if compartida {
                        Toggle("Reparto fijo", isOn: $repartoFijo)
                        if repartoFijo {
                            HStack {
                                Text("Tu parte")
                                Spacer()
                                TextField("50", text: $textoPorcentaje)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: anchoDelPorcentaje)
                                    .accessibilityLabel("Tu parte, en porcentaje")
                                Text("%")
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                } footer: {
                    Text(compartida
                         ? (repartoFijo
                            ? "Cada gasto común se reparte con este porcentaje."
                            : "Cada mes, los gastos se reparten según lo que haya aportado cada uno. La cuenta se ve aparte y no suma a tu patrimonio.")
                         : "Marca la cuenta que compartes con tu pareja para verla aparte, con lo que aporta cada uno y tu parte de cada gasto.")
                }

                if cuenta != nil {
                    Section {
                        Toggle("Archivada", isOn: $archivada)
                        if !tieneMovimientos {
                            Button("Borrar cuenta", role: .destructive, action: pedirBorrado)
                        }
                    } footer: {
                        Text("Una cuenta archivada no cuenta en el patrimonio ni aparece en Inicio. Solo se puede borrar una cuenta sin transacciones ni inversiones.")
                    }
                }
            }
            .listoEnElTeclado()
            .navigationTitle(cuenta == nil ? "Nueva cuenta" : "Editar cuenta")
            .navigationBarTitleDisplayMode(.inline)
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: cuenta == nil, preguntando: $descartando) { cerrar() }
            .onAppear { if inicial == nil { inicial = contenido } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: guardar)
                        .disabled(nombre.limpio.isEmpty || saldo == nil || (compartida && repartoFijo && porcentaje == nil))
                }
            }
            .preguntarAntes(preguntaDeBorrado, mostrando: $confirmarBorrado, alAceptar: eliminar)
            .avisoDeNoBorrar($motivoDeNoBorrar)
            .borraAlSalir(porBorrar)
        }
    }

    /// Antes de preguntar, se mira si se puede: una cuenta con activos no se elimina.
    private func pedirBorrado() {
        guard let cuenta else { return }
        let efecto = Borrador.efecto(de: .cuenta(cuenta.id), en: contexto)
        if let impedimento = efecto.impedimento {
            motivoDeNoBorrar = Borrador.texto(impedimento)
        } else {
            preguntaDeBorrado = .cuenta(cuenta.nombre, metas: efecto.metasSinCuenta.count)
            confirmarBorrado = true
        }
    }

    /// Primero se sale y después se borra: borrar con la cuenta en pantalla cierra la app.
    private func eliminar() {
        guard let cuenta else { return }
        let borrable = Borrable.cuenta(cuenta.id)
        if let alBorrar { alBorrar(borrable) } else { porBorrar = borrable }
        cerrar()
    }

    /// El instante al que se refiere el saldo de partida. Si no se ha cambiado de día, el que ya
    /// tenía la cuenta; si se ha elegido hoy, este momento; si otro día, el cierre de ese día.
    static func instanteDelSaldo(elegido: Date, anterior: Date?, ahora: Date) -> Date {
        if let anterior, Calendar.madrid.isDate(elegido, inSameDayAs: anterior) { return anterior }
        return Saldos.instanteDelSaldo(elDia: elegido, ahora: ahora)
    }

    private func guardar() {
        guard let saldo, !guardando else { return }
        guardando = true
        let nombresTarjetas = tarjetas.map(\.tarjeta).filter { !$0.nombre.isEmpty || !$0.ultimos4.isEmpty }
        let saldoRedondeado = Dinero.redondear(saldo)
        let instante = Self.instanteDelSaldo(elegido: fechaSaldo, anterior: cuenta?.fechaSaldoInicial, ahora: .now)

        if let cuenta {
            cuenta.nombre = nombre.limpio
            cuenta.entidad = entidadGuardada
            cuenta.iban = ibanGuardado
            cuenta.tipo = tipo
            cuenta.saldoInicial = saldoRedondeado
            cuenta.fechaSaldoInicial = instante
            cuenta.tarjetas = nombresTarjetas
            cuenta.archivada = archivada
            cuenta.compartida = compartida
            cuenta.porcentajePropio = compartida && repartoFijo ? porcentaje : nil
        } else {
            let nueva = Cuenta(
                nombre: nombre.limpio, entidad: entidadGuardada, tipo: tipo,
                saldoInicial: saldoRedondeado, fechaSaldoInicial: instante, tarjetas: nombresTarjetas,
                compartida: compartida, porcentajePropio: compartida && repartoFijo ? porcentaje : nil,
                iban: ibanGuardado)
            contexto.insert(CuentaGuardada(nueva, orden: (todas.map(\.orden).max() ?? -1) + 1))
        }
        contexto.guardar()
        cerrar()
    }
}
