import EconoMyCore
import SwiftData
import SwiftUI

/// Las importaciones hechas, de la más reciente a la más antigua, para poder deshacer una:
/// se borran las transacciones que creó y lo que ya estaba vuelve a como estaba.
struct VistaImportaciones: View {
    @Environment(\.modelContext) private var contexto
    @Query(sort: \LoteGuardado.fecha, order: .reverse) private var lotes: [LoteGuardado]
    @Query private var cuentas: [CuentaGuardada]
    @Query(filter: #Predicate<MovimientoGuardado> { $0.loteID != nil }) private var importados: [MovimientoGuardado]
    /// La importación por la que se está preguntando, por su identificador: la fila puede
    /// desaparecer mientras la pregunta sigue abierta.
    @State private var porDeshacer: UUID?
    @State private var aviso = ""
    @State private var motivo: String?

    var body: some View {
        let quedan = Dictionary(grouping: importados, by: \.loteID).mapValues(\.count)
        let nombres = Dictionary(cuentas.map { ($0.id, $0.nombre) }, uniquingKeysWith: { primero, _ in primero })

        List {
            Section {
                ForEach(lotes) { lote in
                    Button {
                        preguntar(lote.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Importaciones.titulo(archivo: lote.archivo))
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                            Text(Importaciones.detalle(
                                fecha: lote.fecha, cuenta: lote.cuentaID.flatMap { nombres[$0] }, quedan: quedan[lote.id] ?? 0))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        // Sin `role: .destructive`: la fila no se va hasta que se confirma.
                        Button("Deshacer") { preguntar(lote.id) }
                            .tint(.red)
                    }
                }
            } footer: {
                Text("Toca una importación para deshacerla: se borran las transacciones que creó y los pagos que ya tenías dejan de estar respaldados por sus líneas del banco.")
            }
        }
        .overlay {
            if lotes.isEmpty {
                ContentUnavailableView(
                    "Sin importaciones", systemImage: "clock.arrow.circlepath",
                    description: Text("Aquí aparecerán los extractos que importes."))
            }
        }
        .navigationTitle("Importaciones")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "¿Deshacer esta importación?",
            isPresented: Binding(get: { porDeshacer != nil }, set: { if !$0 { porDeshacer = nil } }),
            titleVisibility: .visible
        ) {
            Button("Deshacer importación", role: .destructive, action: deshacer)
        } message: {
            Text(aviso)
        }
        .avisoDeNoBorrar($motivo)
    }

    private func preguntar(_ id: UUID) {
        let efecto = Borrador.efecto(de: .importacion(id), en: contexto)
        if let impedimento = efecto.impedimento {
            motivo = Borrador.texto(impedimento)
            return
        }
        aviso = Importaciones.aviso(efecto)
        porDeshacer = id
    }

    private func deshacer() {
        guard let id = porDeshacer else { return }
        porDeshacer = nil
        if let impedimento = Importaciones.deshacer(id, en: contexto) {
            motivo = Borrador.texto(impedimento)
        }
    }
}

/// Deshacer una importación y cómo se cuenta.
@MainActor
enum Importaciones {
    /// Deshace la importación y guarda. Devuelve por qué no se ha podido, o `nil` si se ha
    /// deshecho (si falla el guardado, lo dice la alerta de siempre y no cambia nada).
    @discardableResult
    static func deshacer(_ id: UUID, en contexto: ModelContext) -> ImpedimentoDeBorrado? {
        Borrador.borrar(.importacion(id), en: contexto)
    }

    static func titulo(archivo: String) -> String {
        archivo.isEmpty ? "Extracto" : archivo
    }

    /// «6 nov 2026 · Banco Azul · 23 transacciones».
    static func detalle(fecha: Date, cuenta: String?, quedan: Int) -> String {
        var partes = [Formato.fechaCorta(fecha)]
        if let cuenta { partes.append(cuenta) }
        partes.append(quedan == 1 ? "1 transacción" : "\(quedan) transacciones")
        return partes.joined(separator: " · ")
    }

    /// Lo que va a pasar al deshacer, dicho antes de hacerlo.
    static func aviso(_ efecto: EfectoDeBorrado) -> String {
        var frases: [String] = []
        switch efecto.movimientos.count {
        case 0: frases.append("Ya no queda ninguna de las transacciones que creó.")
        case 1: frases.append("Se borra la transacción que creó, aunque la hayas corregido después.")
        default: frases.append("Se borran las \(efecto.movimientos.count) transacciones que creó, aunque las hayas corregido después.")
        }
        if !efecto.tickets.isEmpty {
            frases.append(efecto.tickets.count == 1 ? "Con ellas se va 1 ticket." : "Con ellas se van \(efecto.tickets.count) tickets.")
        }
        switch efecto.vuelvenASuRespaldo.count {
        case 0: break
        case 1: frases.append("1 pago que ya tenías deja de estar respaldado por el banco.")
        default: frases.append("\(efecto.vuelvenASuRespaldo.count) pagos que ya tenías dejan de estar respaldados por el banco.")
        }
        switch efecto.dejanDeSerTraspaso.count {
        case 0: break
        case 1: frases.append("1 transacción deja de ser un traspaso y vuelve a contar.")
        default: frases.append("\(efecto.dejanDeSerTraspaso.count) transacciones dejan de ser un traspaso y vuelven a contar.")
        }
        frases.append("No se puede recuperar: tendrías que volver a importar el extracto.")
        return frases.joined(separator: " ")
    }
}
