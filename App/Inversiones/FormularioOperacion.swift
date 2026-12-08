import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario de una operación, para saber si ha cambiado.
private struct ContenidoDeOperacion: Equatable {
    var tipo: TipoOperacion
    var fecha: Date
    var cantidad: String
    var precio: String
    var gastos: String
}

/// Apuntar una operación o confirmar una compra pendiente de un plan.
struct FormularioOperacion: View {
    let activoID: UUID
    let operacion: OperacionGuardada?

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    @Query private var guardadas: [OperacionGuardada]
    @State private var tipo: TipoOperacion
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false
    @State private var fecha: Date
    @State private var textoCantidad: String
    @State private var textoPrecio: String
    @State private var textoGastos: String
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDeOperacion?
    @State private var descartando = false

    init(activoID: UUID, operacion: OperacionGuardada?) {
        self.activoID = activoID
        self.operacion = operacion
        _guardadas = Query(filter: #Predicate<OperacionGuardada> { $0.activoID == activoID })
        _tipo = State(initialValue: operacion?.tipo ?? .compra)
        _fecha = State(initialValue: operacion?.fecha ?? .now)
        _textoCantidad = State(initialValue: operacion.map { $0.cantidad > 0 ? Formato.editable($0.cantidad) : "" } ?? "")
        _textoPrecio = State(initialValue: operacion.map { $0.precio > 0 ? Formato.editable($0.precio) : "" } ?? "")
        _textoGastos = State(initialValue: operacion.map { $0.gastos > 0 ? Formato.editable($0.gastos) : "" } ?? "")
    }

    private var contenido: ContenidoDeOperacion {
        ContenidoDeOperacion(
            tipo: tipo, fecha: fecha, cantidad: textoCantidad.limpio, precio: textoPrecio.limpio, gastos: textoGastos.limpio
        )
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    private var pendiente: Bool { operacion?.estado == .pendiente }
    private var cantidad: Decimal { LectorDeImportes.tecleado(textoCantidad) ?? 0 }
    private var precio: Decimal { LectorDeImportes.tecleado(textoPrecio) ?? 0 }
    private var gastos: Decimal { LectorDeImportes.tecleado(textoGastos) ?? 0 }

    private var valida: Bool {
        // Una comisión o retención mal escrita no se guarda como cero: no deja guardar.
        guard textoGastos.limpio.isEmpty || LectorDeImportes.tecleado(textoGastos) != nil else { return false }
        return tipo == .comision ? gastos > 0 : cantidad > 0 && precio > 0
    }

    /// La operación tal como se guardaría.
    private var resultado: Operacion {
        Operacion(
            id: operacion?.id ?? UUID(), activoID: activoID, fecha: fecha, tipo: tipo,
            cantidad: tipo == .comision ? 0 : cantidad, precio: tipo == .comision ? 0 : precio, gastos: gastos,
            planID: operacion?.planID)
    }

    /// Por qué no se puede guardar aunque las cifras estén bien: vender más de lo que hay.
    private var impedimento: String? {
        guard valida else { return nil }
        return ServicioInversiones.motivoParaNoGuardar(resultado, entre: guardadas.map(\.nucleo))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if !pendiente {
                        Picker("Tipo", selection: $tipo) {
                            ForEach(TipoOperacion.allCases, id: \.self) { tipo in
                                Text(tipo.nombre).tag(tipo)
                            }
                        }
                    }
                    DatePicker("Fecha", selection: $fecha, in: Cotas.fechas.lowerBound...Date.now, displayedComponents: .date)
                        .environment(\.locale, Formato.es)
                }
                Section {
                    if tipo != .comision {
                        CampoCifra(titulo: tipo == .dividendo ? "Participaciones que cobran" : "Participaciones",
                                   texto: $textoCantidad, unidad: nil, marcador: "0")
                        CampoCifra(titulo: tipo == .dividendo ? "Dividendo por participación" : "Precio por participación",
                                   texto: $textoPrecio)
                    }
                    CampoCifra(titulo: tipo == .dividendo ? "Retención" : "Comisión", texto: $textoGastos)
                } footer: {
                    if let impedimento {
                        Text(impedimento)
                            .foregroundStyle(.red)
                    } else if valida {
                        let flujo = resultado.flujo
                        Text(flujo < 0 ? "Salen \(Formato.dinero(-flujo)) de la cuenta." : "Entran \(Formato.dinero(flujo)) en la cuenta.")
                    } else if pendiente {
                        Text("Pon la cantidad y el precio reales del extracto de tu bróker.")
                    }
                }
            }
            .listoEnElTeclado()
            .navigationTitle(pendiente ? "Confirmar compra" : operacion == nil ? "Nueva operación" : "Operación")
            .navigationBarTitleDisplayMode(.inline)
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: operacion == nil, preguntando: $descartando) { cerrar() }
            .onAppear { if inicial == nil { inicial = contenido } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(pendiente ? "Confirmar" : "Guardar", action: guardar)
                        .disabled(!valida || impedimento != nil)
                }
            }
        }
    }

    private func guardar() {
        let final = resultado
        guard impedimento == nil, !guardando else { return }
        guardando = true
        if let operacion {
            operacion.tipo = final.tipo
            operacion.fecha = final.fecha
            operacion.cantidad = final.cantidad
            operacion.precio = final.precio
            operacion.gastos = final.gastos
            operacion.estado = .confirmada
        } else {
            contexto.insert(OperacionGuardada(final))
        }
        contexto.guardar()
        cerrar()
    }
}
