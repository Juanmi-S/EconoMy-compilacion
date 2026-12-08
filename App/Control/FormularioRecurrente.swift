import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario de un pago recurrente, para saber si ha cambiado.
private struct ContenidoDeRecurrente: Equatable {
    var comercio: String
    var importe: String
    var esIngreso: Bool
    var periodicidad: Periodicidad
    var proximaFecha: Date
    var categoriaID: UUID?
    var cuentaID: UUID?
}

/// Corregir un pago recurrente (su nombre, importe, cada cuánto se cobra, el próximo cargo, la
/// categoría o la cuenta), decir que no lo es, o añadir uno a mano.
struct FormularioRecurrente: View {
    let edicion: EdicionRecurrente

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    /// Lo que se borra cuando esta hoja ya se ha cerrado.
    @State private var porBorrar: Borrable?
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @State private var comercio = ""
    @State private var textoImporte = ""
    @State private var esIngreso = false
    @State private var periodicidad = Periodicidad.mensual
    @State private var proximaFecha = Date.now
    @State private var categoriaID: UUID?
    @State private var cuentaID: UUID?
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDeRecurrente?
    @State private var descartando = false
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false
    @State private var confirmandoBorrado = false

    init(edicion: EdicionRecurrente) {
        self.edicion = edicion
        if let recurrente = edicion.recurrente {
            _comercio = State(initialValue: recurrente.comercio)
            _textoImporte = State(initialValue: Formato.editable(Dinero.redondear(abs(recurrente.importe))))
            _esIngreso = State(initialValue: recurrente.esIngreso)
            _periodicidad = State(initialValue: recurrente.periodicidad)
            _proximaFecha = State(initialValue: recurrente.proximaFecha)
            _categoriaID = State(initialValue: recurrente.categoriaID)
            _cuentaID = State(initialValue: recurrente.cuentaID)
        }
    }

    /// Lo escrito, listo para guardar. `nil` si falta el nombre o el importe no es mayor que cero.
    static func campos(
        comercio: String, textoImporte: String, esIngreso: Bool, periodicidad: Periodicidad, proximaFecha: Date,
        categoriaID: UUID?, cuentaID: UUID?
    ) -> PagosRecurrentes.Campos? {
        let nombre = comercio.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombre.isEmpty, let tecleado = LectorDeImportes.tecleado(textoImporte) else { return nil }
        let importe = Dinero.redondear(abs(tecleado))
        guard importe > 0, importe <= Cotas.importeMaximo else { return nil }
        return PagosRecurrentes.Campos(
            comercio: nombre, importe: esIngreso ? importe : -importe, periodicidad: periodicidad,
            proximaFecha: proximaFecha, categoriaID: categoriaID, cuentaID: cuentaID)
    }

    private var contenido: ContenidoDeRecurrente {
        ContenidoDeRecurrente(
            comercio: comercio.limpio, importe: textoImporte.limpio, esIngreso: esIngreso, periodicidad: periodicidad,
            proximaFecha: proximaFecha, categoriaID: categoriaID, cuentaID: cuentaID
        )
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    private var campos: PagosRecurrentes.Campos? {
        Self.campos(
            comercio: comercio, textoImporte: textoImporte, esIngreso: esIngreso, periodicidad: periodicidad,
            proximaFecha: proximaFecha, categoriaID: categoriaID, cuentaID: cuentaID)
    }

    /// Lo detectó la app (no se añadió a mano).
    private var esDetectado: Bool { edicion.detectado != nil }
    /// El usuario ya le había cambiado algo a uno detectado.
    private var estaCorregido: Bool { esDetectado && edicion.recurrente?.idFijo != nil }

    /// Las categorías del tipo que toca, más la que ya tuviera aunque esté oculta.
    private var categoriasPosibles: [CategoriaGuardada] {
        categorias.filter { ($0.esIngreso == esIngreso && !$0.oculta) || $0.id == categoriaID }
    }

    /// Las cuentas propias en uso, más la que ya tuviera.
    private var cuentasPosibles: [CuentaGuardada] {
        cuentas.filter { (!$0.archivada && !$0.compartida) || $0.id == cuentaID }
    }

    private var titulo: String {
        guard edicion.recurrente != nil else { return "Nuevo pago recurrente" }
        return esIngreso ? "Ingreso recurrente" : "Pago recurrente"
    }

    private var pie: String {
        if esDetectado {
            return "Lo que no cambies seguirá al día con tus transacciones. Si la fecha ya ha pasado, se toma la siguiente que toque."
        }
        return "La app te avisará antes de cada cargo, aunque todavía no haya ninguna transacción suya."
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre", text: $comercio)
                    if !esDetectado {
                        Picker("Tipo", selection: $esIngreso) {
                            Text("Pago").tag(false)
                            Text("Ingreso").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    CampoCifra(titulo: "Importe", texto: $textoImporte)
                    Picker("Se repite", selection: $periodicidad) {
                        ForEach(Periodicidad.allCases, id: \.self) { periodicidad in
                            Text(periodicidad.texto).tag(periodicidad)
                        }
                    }
                    DatePicker(esIngreso ? "Próximo ingreso" : "Próximo cargo", selection: $proximaFecha, in: Cotas.fechas, displayedComponents: .date)
                        .environment(\.locale, Formato.es)
                } footer: {
                    Text(pie)
                }

                Section {
                    Picker("Categoría", selection: $categoriaID) {
                        Text("Sin categoría").tag(UUID?.none)
                        ForEach(categoriasPosibles) { categoria in
                            Label(categoria.nombre, systemImage: categoria.icono).tag(Optional(categoria.id))
                        }
                    }
                    Picker("Cuenta", selection: $cuentaID) {
                        Text("Sin cuenta").tag(UUID?.none)
                        ForEach(cuentasPosibles) { cuenta in
                            Text(cuenta.nombre).tag(Optional(cuenta.id))
                        }
                    }
                }

                if let recurrente = edicion.recurrente {
                    Section {
                        if estaCorregido {
                            Button("Volver a lo detectado") { quitarCambios(de: recurrente) }
                        }
                        if esDetectado {
                            Button(esIngreso ? "No es un ingreso recurrente" : "No es un pago recurrente", role: .destructive) {
                                PagosRecurrentes.descartar(recurrente, en: contexto)
                                cerrar()
                            }
                        } else {
                            // Uno añadido a mano no se recupera: antes se pregunta.
                            Button("Borrar", role: .destructive) { confirmandoBorrado = true }
                                .preguntarAntes(.recurrente(recurrente.comercio), mostrando: $confirmandoBorrado) {
                                    borrar(recurrente)
                                }
                        }
                    } footer: {
                        if esDetectado {
                            Text("Dejará de salir en la lista, en Inicio y en los avisos. Podrás recuperarlo en «Descartados».")
                        }
                    }
                }
            }
            .listoEnElTeclado()
            .navigationTitle(titulo)
            .navigationBarTitleDisplayMode(.inline)
            .borraAlSalir(porBorrar)
            .onChange(of: esIngreso) {
                // Las categorías de gasto no valen para un ingreso, ni al revés.
                categoriaID = nil
            }
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: edicion.recurrente == nil, preguntando: $descartando) { cerrar() }
            .onAppear { if inicial == nil { inicial = contenido } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: guardar)
                        .disabled(campos == nil)
                }
            }
        }
    }

    private func guardar() {
        guard let campos, !guardando else { return }
        guardando = true
        switch edicion {
        case .nuevo:
            PagosRecurrentes.anadir(campos, en: contexto)
        case let .existente(recurrente, detectado):
            if let detectado {
                PagosRecurrentes.corregir(detectado, con: campos, en: contexto)
            } else if let manual = AjustesRecurrentes.idDelManual(recurrente) {
                PagosRecurrentes.cambiar(manual: manual, por: campos, en: contexto)
            }
        }
        cerrar()
    }

    /// Quita lo que el usuario le cambió: vuelve a valer lo que la app detecta.
    private func quitarCambios(de recurrente: Recurrente) {
        if let ajuste = PagosRecurrentes.ajuste(de: recurrente.id, en: contexto) {
            porBorrar = .ajusteRecurrente(ajuste.id)
        }
        cerrar()
    }

    private func borrar(_ recurrente: Recurrente) {
        if let manual = AjustesRecurrentes.idDelManual(recurrente) {
            porBorrar = .ajusteRecurrente(manual)
        }
        cerrar()
    }
}
