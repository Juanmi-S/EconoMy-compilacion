import EconoMyCore
import SwiftData
import SwiftUI

/// Reglas aprendidas al corregir categorías (PRD, CAT-2).
struct VistaReglas: View {
    @Environment(\.modelContext) private var contexto
    @Query(sort: \ReglaGuardada.patron) private var reglas: [ReglaGuardada]
    @Query private var categorias: [CategoriaGuardada]
    @State private var reglaPorBorrar: UUID?
    @State private var preguntaDeRegla: PreguntaDeBorrado?
    @State private var confirmandoBorrado = false

    var body: some View {
        let categoriasPorID = Dictionary(categorias.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })

        List {
            Section {
                ForEach(reglas) { regla in
                    let categoria = categoriasPorID[regla.categoriaID]
                    HStack(spacing: 12) {
                        IconoCategoria(
                            icono: categoria?.icono ?? "questionmark",
                            color: categoria?.color ?? "#8E8E93",
                            tamano: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(regla.patron)
                            Text("\(descripcion(regla.tipo)) → \(categoria?.nombre ?? "Categoría borrada")")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        // Sin `role: .destructive`: la fila no se va hasta que se confirma.
                        Button("Borrar", systemImage: "trash") {
                            reglaPorBorrar = regla.id
                            preguntaDeRegla = .regla(regla.patron)
                            confirmandoBorrado = true
                        }
                        .tint(.red)
                    }
                }
            } footer: {
                Text("Se crean al corregir la categoría de una transacción. Desliza para borrar una regla.")
            }
        }
        .overlay {
            if reglas.isEmpty {
                ContentUnavailableView(
                    "Sin reglas todavía",
                    systemImage: "checklist",
                    description: Text("Cuando corrijas la categoría de un comercio, EconoMy te ofrecerá recordarla."))
            }
        }
        .preguntarAntes(preguntaDeRegla, mostrando: $confirmandoBorrado) {
            if let id = reglaPorBorrar { Borrador.borrar(.regla(id), en: contexto) }
        }
        .navigationTitle("Reglas de categoría")
        .tituloDePantalla()
    }

    private func descripcion(_ tipo: TipoRegla) -> String {
        switch tipo {
        case .contiene: "Contiene"
        case .empiezaPor: "Empieza por"
        case .exacto: "Es exactamente"
        }
    }
}
