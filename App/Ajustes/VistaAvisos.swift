import EconoMyCore
import SwiftData
import SwiftUI

/// Encender y apagar los avisos, con el permiso de iOS por delante: si iOS no deja avisar, un
/// aviso no se queda encendido en falso.
@MainActor
enum AjustesDeAvisos {
    /// Enciende o apaga el aviso de un presupuesto. Devuelve `false` si se quería encender y
    /// iOS no deja avisar: el presupuesto se queda sin aviso.
    @discardableResult
    static func avisar(
        _ activo: Bool, de presupuesto: PresupuestoGuardado, en contexto: ModelContext,
        centro: any CentroDeAvisos = Avisos.centro
    ) async -> Bool {
        if activo, !(await Recordatorios.pedirPermiso(centro: centro)) {
            presupuesto.avisar = false
            contexto.guardar()
            return false
        }
        presupuesto.avisar = activo
        contexto.guardar()
        return true
    }
}

/// Un presupuesto con el nombre de su categoría, para la lista de avisos.
private struct FilaDeAviso: Identifiable {
    let presupuesto: PresupuestoGuardado
    let nombre: String
    var id: UUID { presupuesto.id }
}

/// Ajustes → Avisos: todos los avisos de la app en una pantalla (paso 7.8). Antes cada uno se
/// encendía en un sitio distinto: en cada presupuesto, en Pagos recurrentes, en Copia de
/// seguridad y en la configuración inicial. Siguen estando allí; aquí se ven juntos.
struct VistaAvisos: View {
    @Environment(\.modelContext) private var contexto
    @Query private var presupuestos: [PresupuestoGuardado]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @AppStorage(AvisosDeControl.claveAvisarPagos) private var avisarPagos = true
    @AppStorage("recordatorioCopia") private var recordarCopia = true
    @AppStorage("ultimaCopia") private var ultimaCopia: Double = 0
    @State private var sinPermiso = false

    /// Los presupuestos, en el orden de sus categorías.
    private var ordenados: [FilaDeAviso] {
        let posicion = Dictionary(
            categorias.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { primero, _ in primero })
        let nombres = Dictionary(categorias.map { ($0.id, $0.nombre) }, uniquingKeysWith: { primero, _ in primero })
        return presupuestos
            .sorted { (posicion[$0.categoriaID] ?? .max) < (posicion[$1.categoriaID] ?? .max) }
            .map { FilaDeAviso(presupuesto: $0, nombre: nombres[$0.categoriaID] ?? "Categoría borrada") }
    }

    var body: some View {
        List {
            Section {
                Toggle("Dos días antes de cada pago", isOn: $avisarPagos)
            } header: {
                Text("Pagos recurrentes")
            } footer: {
                Text("Las suscripciones y los recibos que la app ha detectado.")
            }

            Section {
                if presupuestos.isEmpty {
                    Text("Aún no tienes presupuestos.")
                        .foregroundStyle(.secondary)
                }
                ForEach(ordenados) { fila in
                    Toggle(fila.nombre, isOn: Binding(
                        get: { fila.presupuesto.avisar },
                        set: { activo in
                            Task {
                                if !(await AjustesDeAvisos.avisar(activo, de: fila.presupuesto, en: contexto)) {
                                    sinPermiso = true
                                }
                            }
                        }))
                }
            } header: {
                Text("Presupuestos")
            } footer: {
                Text("Al llegar al 80 % y al 100 % del límite de cada categoría.")
            }

            Section {
                Toggle("Recordármela cada semana", isOn: $recordarCopia)
            } header: {
                Text("Copia de seguridad")
            } footer: {
                Text("Los avisos los prepara este iPhone: no pasan por ningún servidor.")
            }
        }
        .navigationTitle("Avisos")
        .tituloDePantalla()
        .onChange(of: avisarPagos) { _, activo in
            Task {
                // Si iOS no deja avisar, el interruptor no se queda encendido en falso.
                if activo, !(await Recordatorios.pedirPermiso()) {
                    avisarPagos = false
                    sinPermiso = true
                    return
                }
                await AvisosDeControl.programarPagos(contexto: contexto)
            }
        }
        .onChange(of: recordarCopia) { _, activo in
            Task {
                if activo {
                    let ultima = ultimaCopia > 0 ? Date(timeIntervalSince1970: ultimaCopia) : Date.now
                    if !(await Recordatorios.programarCopia(desde: ultima)) {
                        recordarCopia = false
                        sinPermiso = true
                    }
                } else {
                    Recordatorios.cancelarCopia()
                }
            }
        }
        .alert("Avisos", isPresented: $sinPermiso) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(Avisos.sinPermiso)
        }
    }
}
