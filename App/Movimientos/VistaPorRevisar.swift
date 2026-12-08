import EconoMyCore
import SwiftData
import SwiftUI

/// Bandeja «Por revisar»: lo que entró solo espera aquí a que lo confirmes (PRD, MOV-2).
struct VistaPorRevisar: View {
    @Environment(\.modelContext) private var contexto
    // Solo lo que está por revisar: no hace falta cargar todas las transacciones.
    @Query(filter: Consultas.porRevisar(), sort: \MovimientoGuardado.fecha, order: .reverse)
    private var movimientos: [MovimientoGuardado]
    @Query private var categorias: [CategoriaGuardada]
    @Query private var cuentas: [CuentaGuardada]
    @State private var editando: MovimientoGuardado?
    /// La transacción recién descartada, mientras se puede deshacer.
    @State private var descartada: Borrador.TransaccionBorrada?
    @State private var confirmandoTodo = false

    static let avisoDeDescartada = "Transacción descartada"

    /// Confirma lo que estaba por revisar en la lista al aceptar (`vistas`), y solo eso: lo que
    /// entró después sin haberlo visto sigue por revisar. Devuelve si se ha guardado.
    @discardableResult
    static func confirmarLoQueHayPorRevisar(en contexto: ModelContext, vistas: Set<UUID>) -> Bool {
        let descriptor = FetchDescriptor<MovimientoGuardado>(predicate: Consultas.porRevisar())
        let pendientes = contexto.leer(descriptor).filter { vistas.contains($0.id) }
        guard !pendientes.isEmpty else { return false }
        for movimiento in pendientes { movimiento.estado = .confirmado }
        return contexto.guardar()
    }

    var body: some View {
        let pendientes = movimientos.filter { $0.estado == .porRevisar }
        let porDia = Dictionary(grouping: pendientes) { Calendar.madrid.startOfDay(for: $0.fecha) }
        let grupos = porDia.keys.sorted(by: >).map { GrupoDia(dia: $0, movimientos: porDia[$0] ?? []) }
        let categoriasPorID = Dictionary(categorias.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
        let cuentasPorID = Dictionary(cuentas.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })

        List {
            if !pendientes.isEmpty {
                Section {
                    Text("Desliza a la derecha para confirmar y a la izquierda para descartar. Toca una para corregirla.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(grupos) { grupo in
                Section(Formato.dia(grupo.dia)) {
                    ForEach(grupo.movimientos) { movimiento in
                        Button {
                            editando = movimiento
                        } label: {
                            FilaMovimiento(
                                movimiento: movimiento,
                                categoria: movimiento.categoriaID.flatMap { categoriasPorID[$0] },
                                cuenta: movimiento.cuentaID.flatMap { cuentasPorID[$0] })
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .leading) {
                            Button {
                                withAnimation { movimiento.estado = .confirmado }
                                if contexto.guardar() { Hapticos.hecho() }
                            } label: {
                                Label("Confirmar", systemImage: "checkmark")
                            }
                            .tint(.accentColor)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                // Un gesto basta para descartar, así que se puede deshacer.
                                let id = movimiento.id
                                if let copia = Borrador.borrarParaDeshacer(id, en: contexto) {
                                    withAnimation { descartada = copia }
                                }
                            } label: {
                                Label("Descartar", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if pendientes.isEmpty {
                ContentUnavailableView(
                    "Todo revisado",
                    systemImage: "checkmark.circle",
                    description: Text("Los pagos con Apple Pay y lo que apuntes con Siri aparecerán aquí para que les eches un vistazo."))
            }
        }
        .navigationTitle("Por revisar")
        .tituloDePantalla()
        .toolbar {
            if !pendientes.isEmpty {
                Button("Confirmar todo") { confirmandoTodo = true }
            }
        }
        .preguntarAntes(.confirmarTodo(pendientes.count), mostrando: $confirmandoTodo, destructivo: false) {
            // Solo lo que hay en la lista al aceptar: lo que llegue después (un pago por el
            // Atajo mientras se confirma) no se ha visto y se queda por revisar.
            let vistas = Set(pendientes.map(\.id))
            withAnimation {
                if Self.confirmarLoQueHayPorRevisar(en: contexto, vistas: vistas) { Hapticos.hecho() }
            }
        }
        .ofreceDeshacer($descartada, texto: Self.avisoDeDescartada)
        .sheet(item: $editando) { movimiento in
            FormularioMovimiento(movimiento: movimiento)
        }
    }
}
