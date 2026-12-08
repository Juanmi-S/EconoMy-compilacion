import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario de una meta, para saber si ha cambiado.
private struct ContenidoDeMeta: Equatable {
    var nombre: String
    var objetivo: String
    var conFecha: Bool
    var fecha: Date
    var cuentaID: UUID?
    var icono: String
}

struct FormularioMeta: View {
    let meta: MetaGuardada?

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    /// Lo que se borra cuando esta hoja ya se ha cerrado.
    @State private var porBorrar: Borrable?
    @State private var confirmandoBorrado = false
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query private var metas: [MetaGuardada]
    @State private var nombre: String
    @State private var textoObjetivo: String
    @State private var conFecha: Bool
    @State private var fecha: Date
    @State private var cuentaID: UUID?
    @State private var icono: String
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDeMeta?
    @State private var descartando = false
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false

    static let iconos = ["target", "airplane", "car.fill", "house.fill", "graduationcap.fill", "gift.fill", "heart.fill", "laptopcomputer"]

    init(meta: MetaGuardada?) {
        self.meta = meta
        _nombre = State(initialValue: meta?.nombre ?? "")
        _textoObjetivo = State(initialValue: meta.map { Formato.editable($0.objetivo) } ?? "")
        _conFecha = State(initialValue: meta?.fechaLimite != nil)
        _fecha = State(initialValue: meta?.fechaLimite
                       ?? Calendar.madrid.date(byAdding: .year, value: 1, to: .now) ?? .now)
        _cuentaID = State(initialValue: meta?.cuentaID)
        _icono = State(initialValue: meta?.icono ?? "target")
    }

    private var contenido: ContenidoDeMeta {
        ContenidoDeMeta(nombre: nombre.limpio, objetivo: textoObjetivo.limpio, conFecha: conFecha, fecha: fecha, cuentaID: cuentaID, icono: icono)
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    private var objetivo: Decimal? {
        guard let valor = LectorDeImportes.tecleado(textoObjetivo), valor > 0 else { return nil }
        return valor
    }

    /// Las cuentas entre las que elegir: una cuenta lleva una sola meta, así que las que ya
    /// tienen la suya no se ofrecen. La de la meta que se está editando, sí.
    static func cuentasParaElegir(_ cuentas: [CuentaGuardada], metas: [MetaGuardada], editando: UUID?) -> [Cuenta] {
        Ahorro.cuentasLibres(cuentas.map(\.nucleo), metas: metas.map(\.nucleo), editando: editando)
    }

    /// Lo que se dice bajo el selector.
    static func pie(hayLibres: Bool) -> String {
        hayLibres
            ? "Lo ahorrado es el saldo de esa cuenta. Cada cuenta lleva una sola meta."
            : "Cada cuenta lleva una sola meta, y todas las tuyas tienen ya la suya. Crea otra cuenta en Ajustes → Cuentas y tarjetas."
    }

    var body: some View {
        let libres = Self.cuentasParaElegir(cuentas, metas: metas, editando: meta?.id)

        NavigationStack {
            Form {
                Section {
                    TextField("Nombre", text: $nombre, prompt: Text("Viaje a Japón"))
                    CampoCifra(titulo: "Objetivo", texto: $textoObjetivo)
                    Picker("Cuenta", selection: $cuentaID) {
                        Text("Elige una").tag(UUID?.none)
                        ForEach(libres) { cuenta in
                            Text(cuenta.nombre).tag(Optional(cuenta.id))
                        }
                    }
                } footer: {
                    Text(Self.pie(hayLibres: !libres.isEmpty))
                }
                Section {
                    Toggle("Fecha límite", isOn: $conFecha)
                    if conFecha {
                        DatePicker("Para", selection: $fecha, in: Date.now...Cotas.fechas.upperBound, displayedComponents: .date)
                            .environment(\.locale, Formato.es)
                    }
                } footer: {
                    Text("Con fecha, te digo cuánto apartar cada mes para llegar a tiempo.")
                }
                Section("Símbolo") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                        ForEach(Self.iconos, id: \.self) { simbolo in
                            Button { icono = simbolo } label: {
                                Image(systemName: simbolo)
                                    .font(.title3)
                                    .frame(width: 44, height: 44)
                                    .background(icono == simbolo ? Color.accentColor.opacity(0.18) : .clear, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Estilo.nombreDeIcono(simbolo))
                            .accessibilityAddTraits(icono == simbolo ? .isSelected : [])
                        }
                    }
                }
                if let meta {
                    Section {
                        Button("Borrar meta", role: .destructive) { confirmandoBorrado = true }
                    }
                }
            }
            .preguntarAntes(.meta(meta?.nombre ?? nombre), mostrando: $confirmandoBorrado) {
                if let meta { porBorrar = .meta(meta.id) }
                cerrar()
            }
            .listoEnElTeclado()
            .navigationTitle(meta == nil ? "Nueva meta" : "Meta")
            .navigationBarTitleDisplayMode(.inline)
            .borraAlSalir(porBorrar)
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: meta == nil, preguntando: $descartando) { cerrar() }
            .onAppear { if inicial == nil { inicial = contenido } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: guardar)
                        .disabled(nombre.limpio.isEmpty || objetivo == nil || cuentaID == nil)
                }
            }
        }
    }

    private func guardar() {
        guard let objetivo, !guardando else { return }
        // Por si otra meta se ha quedado con esa cuenta mientras el formulario estaba abierto.
        let ocupada = metas.contains { $0.id != meta?.id && $0.cuentaID == cuentaID }
        guard !ocupada else { return }
        guardando = true
        let limite = conFecha ? fecha : nil
        if let meta {
            meta.nombre = nombre.limpio
            meta.objetivo = objetivo
            meta.fechaLimite = limite
            meta.cuentaID = cuentaID
            meta.icono = icono
        } else {
            contexto.insert(MetaGuardada(Meta(
                nombre: nombre.limpio, objetivo: objetivo, fechaLimite: limite, cuentaID: cuentaID, icono: icono)))
        }
        contexto.guardar()
        cerrar()
    }
}
