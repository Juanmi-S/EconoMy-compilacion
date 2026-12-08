import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario de una categoría, para saber si ha cambiado.
private struct ContenidoDeCategoria: Equatable {
    var nombre: String
    var grupo: GrupoCategoria
    var icono: String
    var color: String
    var oculta: Bool
}

struct FormularioCategoria: View {
    let categoria: CategoriaGuardada?

    @Environment(\.dismiss) private var cerrar
    @Environment(\.modelContext) private var contexto
    @Query private var todas: [CategoriaGuardada]

    @State private var nombre = ""
    @State private var grupo: GrupoCategoria = .necesidades
    @State private var icono = "tag.fill"
    @State private var color = "#4E8F64"
    @State private var oculta = false
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDeCategoria?
    @State private var descartando = false
    /// Se pone al guardar y no se quita: el guardado siempre cierra la hoja, y un segundo toque que
    /// llegara antes de que se cierre repetiría el guardado.
    @State private var guardando = false

    private let columnas = Array(repeating: GridItem(.flexible()), count: 6)

    init(categoria: CategoriaGuardada?) {
        self.categoria = categoria
        if let categoria {
            _nombre = State(initialValue: categoria.nombre)
            _grupo = State(initialValue: categoria.grupo)
            _icono = State(initialValue: categoria.icono)
            _color = State(initialValue: categoria.color)
            _oculta = State(initialValue: categoria.oculta)
        }
    }

    private var contenido: ContenidoDeCategoria {
        ContenidoDeCategoria(nombre: nombre.limpio, grupo: grupo, icono: icono, color: color, oculta: oculta)
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        IconoCategoria(icono: icono, color: color, tamano: 64)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }

                Section {
                    TextField("Nombre", text: $nombre)
                    Picker("Grupo", selection: $grupo) {
                        ForEach(GrupoCategoria.allCases, id: \.self) { grupo in
                            Text(grupo.nombre).tag(grupo)
                        }
                    }
                    Toggle("Oculta", isOn: $oculta)
                }

                Section("Icono") {
                    LazyVGrid(columns: columnas, spacing: 12) {
                        ForEach(Estilo.iconosCategoria, id: \.self) { simbolo in
                            Button {
                                icono = simbolo
                            } label: {
                                Image(systemName: simbolo)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        simbolo == icono ? Color(categoria: color).opacity(0.25) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Estilo.nombreDeIcono(simbolo))
                            .accessibilityAddTraits(simbolo == icono ? .isSelected : [])
                        }
                    }
                }

                Section("Color") {
                    LazyVGrid(columns: columnas, spacing: 12) {
                        ForEach(Estilo.coloresCategoria, id: \.self) { hex in
                            Button {
                                color = hex
                            } label: {
                                Circle()
                                    .fill(Color(categoria: hex))
                                    .frame(width: 32, height: 32)
                                    .overlay {
                                        if hex == color {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    // El círculo se ve de 32 pt, pero se toca en 44 × 44 (DESIGN.md).
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Estilo.nombreDeColor(hex))
                            .accessibilityAddTraits(hex == color ? .isSelected : [])
                        }
                    }
                }
            }
            .navigationTitle(categoria == nil ? "Nueva categoría" : "Editar categoría")
            .navigationBarTitleDisplayMode(.inline)
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: categoria == nil, preguntando: $descartando) { cerrar() }
            .onAppear { if inicial == nil { inicial = contenido } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: guardar)
                        .disabled(nombre.limpio.isEmpty)
                }
            }
        }
    }

    private func guardar() {
        guard !guardando else { return }
        guardando = true
        if let categoria {
            categoria.nombre = nombre.limpio
            categoria.grupo = grupo
            categoria.icono = icono
            categoria.color = color
            categoria.oculta = oculta
        } else {
            let nueva = Categoria(
                nombre: nombre.limpio, icono: icono, color: color, grupo: grupo,
                oculta: oculta, orden: (todas.map(\.orden).max() ?? -1) + 1)
            contexto.insert(CategoriaGuardada(nueva))
        }
        contexto.guardar()
        cerrar()
    }
}
