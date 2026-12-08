import EconoMyCore
import SwiftData
import SwiftUI

/// El precio de hoy de un activo, a mano (PRD, INV-4).
struct FormularioPrecio: View {
    let activo: ActivoGuardado
    let ultimo: Decimal?

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    @State private var texto = ""
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: String?
    @State private var descartando = false
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false

    /// `true` si se ha escrito algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: texto.limpio)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CampoCifra(titulo: "Precio", texto: $texto, marcador: ultimo.map(Formato.editable) ?? "0,00")
                } footer: {
                    Text("El precio de una participación hoy. Con los precios automáticos (Ajustes → Inversiones) se pone solo.")
                }
            }
            .listoEnElTeclado()
            .navigationTitle(activo.nombre)
            .navigationBarTitleDisplayMode(.inline)
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: true, preguntando: $descartando) { cerrar() }
            .onAppear { if inicial == nil { inicial = texto.limpio } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        guard !guardando else { return }
                        guardando = true
                        if let valor = LectorDeImportes.tecleado(texto), valor > 0 {
                            contexto.insert(PrecioGuardado(PrecioActivo(activoID: activo.id, fecha: .now, valor: valor)))
                            contexto.guardar()
                        }
                        cerrar()
                    }
                    .disabled((LectorDeImportes.tecleado(texto) ?? 0) <= 0)
                }
            }
        }
    }
}
