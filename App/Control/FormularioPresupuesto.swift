import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario de un presupuesto, para saber si ha cambiado.
private struct ContenidoDePresupuesto: Equatable {
    var categoriaID: UUID?
    var limite: String
    var avisar: Bool
}

/// Crear o cambiar un presupuesto: categoría, límite al mes y avisos.
struct FormularioPresupuesto: View {
    let edicion: EdicionPresupuesto

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    /// Lo que se borra cuando esta hoja ya se ha cerrado.
    @State private var porBorrar: Borrable?
    @State private var confirmandoBorrado = false
    @Query private var presupuestos: [PresupuestoGuardado]
    @Query private var cuentas: [CuentaGuardada]
    @Query private var movimientos: [MovimientoGuardado]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @State private var categoriaID: UUID?
    @State private var textoLimite = ""
    @State private var avisar = true
    /// Lo gastado de media, que no se repite al teclear el límite (ver `CalculosPresupuestos.gastoMedio`).
    @State private var memoriaDeLaMedia = Memoria<GastoMedio?>()
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDePresupuesto?
    @State private var descartando = false
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false

    init(edicion: EdicionPresupuesto) {
        self.edicion = edicion
        if let presupuesto = edicion.presupuesto {
            _categoriaID = State(initialValue: presupuesto.categoriaID)
            _textoLimite = State(initialValue: Formato.editable(presupuesto.limite))
            _avisar = State(initialValue: presupuesto.avisar)
        }
    }

    private var contenido: ContenidoDePresupuesto {
        ContenidoDePresupuesto(categoriaID: categoriaID, limite: textoLimite.limpio, avisar: avisar)
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    private var limite: Decimal? {
        guard let valor = LectorDeImportes.tecleado(textoLimite), valor > 0 else { return nil }
        return valor
    }

    /// Las categorías de gasto visibles que aún no tienen presupuesto.
    private var libres: [CategoriaGuardada] {
        let conPresupuesto = Set(presupuestos.map(\.categoriaID))
        return categorias.filter { !$0.oculta && !$0.esIngreso && !conPresupuesto.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let presupuesto = edicion.presupuesto {
                        let categoria = categorias.first { $0.id == presupuesto.categoriaID }
                        HStack(spacing: 12) {
                            IconoCategoria(icono: categoria?.icono ?? "tag.fill", color: categoria?.color ?? "#8E8E93", tamano: 30)
                            Text(categoria?.nombre ?? "Categoría borrada")
                        }
                    } else {
                        Picker("Categoría", selection: $categoriaID) {
                            Text("Elige una").tag(UUID?.none)
                            ForEach(libres) { categoria in
                                Text(categoria.nombre).tag(Optional(categoria.id))
                            }
                        }
                    }
                    CampoCifra(titulo: "Límite al mes", texto: $textoLimite)
                } footer: {
                    if edicion.presupuesto == nil && libres.isEmpty {
                        Text("Todas tus categorías de gasto ya tienen presupuesto.")
                    }
                }

                if let categoriaID, let media = gastoMedio(de: categoriaID) {
                    Section {
                        LabeledContent("Gastas de media") {
                            Text("\(Formato.dinero(media.media)) al mes")
                                .monospacedDigit()
                        }
                    } footer: {
                        Text(media.meses == 1 ? "Lo que gastaste el mes pasado." : "Media de los últimos \(media.meses) meses.")
                    }
                }

                Section {
                    Toggle("Avisarme al 80 % y al 100 %", isOn: $avisar)
                }

                if let presupuesto = edicion.presupuesto {
                    Section {
                        Button("Quitar presupuesto", role: .destructive) { confirmandoBorrado = true }
                    }
                }
            }
            .preguntarAntes(
                .presupuesto(de: categorias.first { $0.id == edicion.presupuesto?.categoriaID }?.nombre),
                mostrando: $confirmandoBorrado
            ) {
                if let presupuesto = edicion.presupuesto {
                    AvisosDeControl.olvidarAvisos(de: presupuesto.categoriaID)
                    porBorrar = .presupuesto(presupuesto.id)
                }
                cerrar()
            }
            .listoEnElTeclado()
            .navigationTitle(edicion.presupuesto == nil ? "Nuevo presupuesto" : "Presupuesto")
            .navigationBarTitleDisplayMode(.inline)
            .borraAlSalir(porBorrar)
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: edicion.presupuesto == nil, preguntando: $descartando) { cerrar() }
            .onAppear { if inicial == nil { inicial = contenido } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: guardar)
                        .disabled(limite == nil || categoriaID == nil)
                }
            }
        }
    }

    private func gastoMedio(de categoriaID: UUID) -> GastoMedio? {
        CalculosPresupuestos.gastoMedio(
            de: categoriaID, cuentas: cuentas, movimientos: movimientos, categorias: categorias,
            memoria: memoriaDeLaMedia)
    }

    private func guardar() {
        guard let limite, let categoriaID, !guardando else { return }
        guardando = true
        if let presupuesto = edicion.presupuesto {
            presupuesto.limite = limite
            presupuesto.avisar = avisar
        } else {
            contexto.insert(PresupuestoGuardado(Presupuesto(categoriaID: categoriaID, limite: limite, avisar: avisar)))
        }
        contexto.guardar()
        // Con el límite nuevo, los avisos de este mes vuelven a empezar, sin avisar de lo ya alcanzado.
        AvisosDeControl.olvidarAvisos(de: categoriaID)
        AvisosDeControl.darPorAvisado(contexto: contexto)
        if avisar {
            Task { _ = await Recordatorios.pedirPermiso() }
        }
        cerrar()
    }
}
