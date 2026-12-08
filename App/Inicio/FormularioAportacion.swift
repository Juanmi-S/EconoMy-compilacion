import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario de una aportación, para saber si ha cambiado.
private struct ContenidoDeAportacion: Equatable {
    var importe: String
    var fecha: Date
    var origenID: UUID?
}

/// Registra una aportación a la cuenta compartida. La tuya sale de una de tus cuentas y
/// cuenta como gasto tuyo («Gastos de casa»); la de tu pareja solo entra en la compartida.
struct FormularioAportacion: View {
    let compartida: CuentaGuardada
    let aportante: Aportante

    @Environment(\.dismiss) private var cerrar
    @Environment(\.modelContext) private var contexto
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]

    @State private var textoImporte = ""
    @State private var fecha = Date.now
    @State private var origenID: UUID?
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDeAportacion?
    @State private var descartando = false
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false

    private var contenido: ContenidoDeAportacion {
        ContenidoDeAportacion(importe: textoImporte.limpio, fecha: fecha, origenID: origenID)
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    private var importe: Decimal? {
        guard let valor = LectorDeImportes.tecleado(textoImporte) else { return nil }
        let redondeado = Dinero.redondear(abs(valor))
        return redondeado > 0 ? redondeado : nil
    }

    var body: some View {
        let propias = cuentas.filter { !$0.compartida && !$0.archivada }

        NavigationStack {
            Form {
                Section {
                    TextField("0,00 €", text: $textoImporte)
                        .keyboardType(.decimalPad)
                        .font(.largeTitle.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .accessibilityLabel("Importe")
                    DatePicker("Fecha", selection: $fecha, in: Cotas.fechas, displayedComponents: .date)
                }
                if aportante == .yo {
                    Section {
                        Picker("Desde", selection: $origenID) {
                            Text("Elige una cuenta").tag(UUID?.none)
                            ForEach(propias) { cuenta in
                                Text(cuenta.nombre).tag(Optional(cuenta.id))
                            }
                        }
                    } footer: {
                        Text("Se apunta como gasto «Gastos de casa» en esa cuenta y como aportación tuya en \(compartida.nombre).")
                    }
                } else {
                    Section {
                    } footer: {
                        Text("Se apunta como aportación de tu pareja en \(compartida.nombre).")
                    }
                }
            }
            .listoEnElTeclado()
            .navigationTitle(aportante == .yo ? "Tu aportación" : "Aportación de tu pareja")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: guardar)
                        .disabled(importe == nil || (aportante == .yo && origenID == nil))
                }
            }
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: true, preguntando: $descartando) { cerrar() }
            .onAppear {
                if origenID == nil { origenID = propias.first?.id }
                // La cuenta de partida ya está puesta: lo de partida se apunta una sola vez, después.
                if inicial == nil { inicial = contenido }
            }
        }
    }

    private func guardar() {
        guard let importe, !guardando else { return }
        guardando = true
        do {
            try Aportaciones.registrar(
                importe: importe, fecha: fecha, aportante: aportante, compartida: compartida.nucleo,
                origenID: origenID, categoriaID: aportante == .yo ? categoriaGastosComunes() : nil, en: contexto)
        } catch {
            ErroresDeGuardado.compartido.alGuardar(
                error, mensaje: "No se ha podido guardar la aportación. Vuelve a intentarlo.")
        }
        cerrar()
    }

    /// La categoría «Gastos de casa» (o «Gastos comunes», su nombre antiguo); se crea la primera vez.
    private func categoriaGastosComunes() -> UUID {
        if let existente = categorias.first(where: { $0.nombre == "Gastos de casa" || $0.nombre == "Gastos comunes" }) {
            return existente.id
        }
        let nueva = Categoria(
            nombre: "Gastos de casa", icono: "person.2.fill", color: "#47909B", grupo: .necesidades,
            orden: (categorias.map(\.orden).max() ?? 0) + 1)
        contexto.insert(CategoriaGuardada(nueva))
        return nueva.id
    }
}
