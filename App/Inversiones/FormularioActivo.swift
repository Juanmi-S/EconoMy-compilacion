import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario de un activo, para saber si ha cambiado.
private struct ContenidoDeActivo: Equatable {
    var nombre: String
    var isin: String
    var tipo: TipoActivo
    var cuenta: UUID?
    var cantidad: String
    var precio: String
    var fecha: Date
}

/// Alta o edición de un activo. Al darlo de alta se puede apuntar la posición que ya tienes
/// (cantidad y precio medio), que entra como una compra en esa fecha.
struct FormularioActivo: View {
    var cuentaID: UUID?
    var activo: ActivoGuardado?
    /// Si debajo está la ficha de este activo, es ella la que lo borra, cuando ya ha salido.
    var alBorrar: ((Borrable) -> Void)?

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @State private var nombre = ""
    @State private var isin = ""
    @State private var tipo: TipoActivo = .etf
    @State private var cuenta: UUID?
    @State private var textoCantidad = ""
    @State private var textoPrecio = ""
    @State private var fecha = Date.now
    @State private var confirmarBorrado = false
    /// Lo que se borra cuando esta hoja ya se ha cerrado.
    @State private var porBorrar: Borrable?
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDeActivo?
    @State private var descartando = false
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false

    init(cuentaID: UUID?, activo: ActivoGuardado? = nil, alBorrar: ((Borrable) -> Void)? = nil) {
        self.cuentaID = cuentaID
        self.activo = activo
        self.alBorrar = alBorrar
        _nombre = State(initialValue: activo?.nombre ?? "")
        _isin = State(initialValue: activo?.isin ?? "")
        _tipo = State(initialValue: activo?.tipo ?? .etf)
        _cuenta = State(initialValue: activo?.cuentaID ?? cuentaID)
    }

    private var contenido: ContenidoDeActivo {
        ContenidoDeActivo(
            nombre: nombre.limpio, isin: isin.limpio, tipo: tipo, cuenta: cuenta, cantidad: textoCantidad.limpio,
            precio: textoPrecio.limpio, fecha: fecha
        )
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    private var deInversion: [CuentaGuardada] {
        cuentas.filter { !$0.archivada && !$0.compartida && $0.tipo == .inversion }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre", text: $nombre, prompt: Text("MSCI World"))
                    TextField("ISIN (opcional)", text: $isin, prompt: Text("IE00B4L5Y983"))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    Picker("Tipo", selection: $tipo) {
                        ForEach(TipoActivo.allCases, id: \.self) { tipo in
                            Text(tipo.nombre).tag(tipo)
                        }
                    }
                    Picker("Cuenta", selection: $cuenta) {
                        Text("Ninguna").tag(UUID?.none)
                        ForEach(deInversion) { cuenta in
                            Text(cuenta.nombre).tag(Optional(cuenta.id))
                        }
                    }
                } footer: {
                    if deInversion.isEmpty {
                        Text("Crea en Ajustes una cuenta de tipo Inversión (la de tu bróker) para que las compras muevan su efectivo.")
                    }
                }

                if activo == nil {
                    Section {
                        CampoCifra(titulo: "Participaciones", texto: $textoCantidad, unidad: nil, marcador: "0")
                        CampoCifra(titulo: "Precio medio de compra", texto: $textoPrecio)
                        DatePicker("Desde", selection: $fecha, in: Cotas.fechas.lowerBound...Date.now, displayedComponents: .date)
                            .environment(\.locale, Formato.es)
                    } header: {
                        Text("Lo que ya tienes")
                    } footer: {
                        Text("Si quieres una TIR exacta, apunta después tu historial de compras en vez de la posición.")
                    }
                } else {
                    Section {
                        Button("Borrar activo", role: .destructive) { confirmarBorrado = true }
                    }
                }
            }
            .listoEnElTeclado()
            .navigationTitle(activo == nil ? "Nuevo activo" : "Editar activo")
            .navigationBarTitleDisplayMode(.inline)
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: activo == nil, preguntando: $descartando) { cerrar() }
            .onAppear { if inicial == nil { inicial = contenido } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: guardar)
                        .disabled(nombre.limpio.isEmpty)
                }
            }
            .confirmationDialog("¿Borrar «\(nombre)»?", isPresented: $confirmarBorrado, titleVisibility: .visible) {
                Button("Borrar activo y operaciones", role: .destructive, action: borrar)
            } message: {
                Text("Se borran también sus operaciones, precios y plan. No podrás recuperarlos.")
            }
            .borraAlSalir(porBorrar)
        }
    }

    private func guardar() {
        guard !guardando else { return }
        guardando = true
        let id: UUID
        if let activo {
            let nuevoISIN = isin.limpio.uppercased()
            // Otro ISIN, nombre o tipo puede ser otro producto: se vuelve a buscar su cotización.
            if activo.isin != nuevoISIN || activo.nombre != nombre.limpio || activo.tipo != tipo {
                ServicioPrecios.olvidarCotizacion(de: activo)
            }
            activo.nombre = nombre.limpio
            activo.isin = nuevoISIN
            activo.tipo = tipo
            activo.cuentaID = cuenta
            id = activo.id
        } else {
            let nuevo = Activo(isin: isin.limpio.uppercased(), nombre: nombre.limpio, tipo: tipo, cuentaID: cuenta)
            contexto.insert(ActivoGuardado(nuevo))
            if let cantidad = LectorDeImportes.tecleado(textoCantidad), cantidad > 0,
               let precio = LectorDeImportes.tecleado(textoPrecio), precio > 0 {
                contexto.insert(OperacionGuardada(Operacion(
                    activoID: nuevo.id, fecha: fecha, tipo: .compra, cantidad: cantidad, precio: precio)))
            }
            id = nuevo.id
        }
        contexto.guardar()
        Task { await ServicioPrecios.actualizar(contexto: contexto, forzar: true, soloActivo: id) }
        cerrar()
    }

    /// Primero se sale y después se borra: borrar con el activo en pantalla cierra la app.
    private func borrar() {
        guard let activo else { return }
        let borrable = Borrable.activo(activo.id)
        if let alBorrar { alBorrar(borrable) } else { porBorrar = borrable }
        cerrar()
    }
}
