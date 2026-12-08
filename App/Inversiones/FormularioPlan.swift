import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario de un plan de inversión, para saber si ha cambiado.
private struct ContenidoDePlan: Equatable {
    var importe: String
    var periodicidad: PeriodicidadPlan
    var dia: Int
    var inicio: Date
    var activo: Bool
}

/// Crear, cambiar, pausar o quitar el plan de inversión de un activo (PRD, INV-2).
struct FormularioPlan: View {
    let activoID: UUID
    let plan: PlanGuardado?

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    /// Lo que se borra cuando esta hoja ya se ha cerrado.
    @State private var porBorrar: Borrable?
    @State private var confirmandoBorrado = false
    @State private var textoImporte: String
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false
    @State private var periodicidad: PeriodicidadPlan
    @State private var dia: Int
    @State private var inicio: Date
    @State private var activo: Bool
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDePlan?
    @State private var descartando = false

    init(activoID: UUID, plan: PlanGuardado?) {
        self.activoID = activoID
        self.plan = plan
        _textoImporte = State(initialValue: plan.map { Formato.editable($0.importe) } ?? "")
        _periodicidad = State(initialValue: plan?.periodicidad ?? .mensual)
        _dia = State(initialValue: plan?.dia ?? 1)
        _inicio = State(initialValue: plan?.inicio ?? .now)
        _activo = State(initialValue: plan?.activo ?? true)
    }

    private var contenido: ContenidoDePlan {
        ContenidoDePlan(importe: textoImporte.limpio, periodicidad: periodicidad, dia: dia, inicio: inicio, activo: activo)
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    private var importe: Decimal? {
        guard let valor = LectorDeImportes.tecleado(textoImporte), valor > 0 else { return nil }
        return valor
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CampoCifra(titulo: "Importe", texto: $textoImporte)
                    Picker("Cada cuánto", selection: $periodicidad) {
                        Text("Cada semana").tag(PeriodicidadPlan.semanal)
                        Text("Cada dos semanas").tag(PeriodicidadPlan.quincenal)
                        Text("Cada mes").tag(PeriodicidadPlan.mensual)
                        Text("Cada tres meses").tag(PeriodicidadPlan.trimestral)
                    }
                    if periodicidad == .mensual || periodicidad == .trimestral {
                        Picker("Día", selection: $dia) {
                            ForEach(1...28, id: \.self) { Text("\($0)").tag($0) }
                        }
                    }
                    DatePicker("Desde", selection: $inicio, in: Cotas.fechas, displayedComponents: .date)
                        .environment(\.locale, Formato.es)
                } footer: {
                    Text("En cada fecha se apunta una compra por confirmar con la cantidad y el precio reales.")
                }
                if plan != nil {
                    Section {
                        Toggle("Plan activo", isOn: $activo)
                        Button("Quitar plan", role: .destructive) { confirmandoBorrado = true }
                    }
                }
            }
            .preguntarAntes(.plan, mostrando: $confirmandoBorrado) {
                if let plan { porBorrar = .plan(plan.id) }
                cerrar()
            }
            .listoEnElTeclado()
            .navigationTitle(plan == nil ? "Nuevo plan" : "Plan de inversión")
            .navigationBarTitleDisplayMode(.inline)
            .borraAlSalir(porBorrar)
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: plan == nil, preguntando: $descartando) { cerrar() }
            .onAppear { if inicial == nil { inicial = contenido } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: guardar)
                        .disabled(importe == nil)
                }
            }
        }
    }

    private func guardar() {
        guard let importe, !guardando else { return }
        guardando = true
        if let plan {
            plan.importe = importe
            plan.periodicidad = periodicidad
            plan.dia = dia
            plan.inicio = inicio
            ServicioInversiones.poner(plan, enMarcha: activo)
        } else {
            // Las fechas anteriores a hoy no se apuntan: lo ya comprado se añade como operaciones.
            let ayer = Calendar.madrid.date(byAdding: .day, value: -1, to: .now)
            contexto.insert(PlanGuardado(PlanDeInversion(
                activoID: activoID, importe: importe, periodicidad: periodicidad, dia: dia, inicio: inicio,
                generadoHasta: inicio < .now ? ayer : nil)))
        }
        contexto.guardar()
        ServicioInversiones.generarAportaciones(contexto: contexto)
        cerrar()
    }
}
