import EconoMyCore
import SwiftData
import SwiftUI

/// Gestión de categorías (PRD, CAT-3).
struct VistaCategorias: View {
    @Environment(\.modelContext) private var contexto
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @State private var editando: CategoriaGuardada?
    @State private var creando = false
    /// La categoría con transacciones que se quiere borrar: hay que decir a cuál pasan.
    @State private var reasignando: CategoriaPorBorrar?
    @State private var motivoDeNoBorrar: String?
    /// La categoría sin transacciones que se va a borrar, una vez que el usuario lo confirme.
    @State private var categoriaPorBorrar: UUID?
    @State private var preguntaDeCategoria: PreguntaDeBorrado?
    @State private var confirmandoBorrado = false

    var body: some View {
        List {
            seccion("Gastos", categorias.filter { !$0.esIngreso })
            seccion("Ingresos", categorias.filter(\.esIngreso))
        }
        .navigationTitle("Categorías")
        .tituloDePantalla()
        .toolbar {
            Button {
                creando = true
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("Nueva categoría")
        }
        .sheet(item: $editando) { categoria in
            FormularioCategoria(categoria: categoria)
        }
        .sheet(isPresented: $creando) {
            FormularioCategoria(categoria: nil)
        }
        .sheet(item: $reasignando) { categoria in
            HojaPasarTransacciones(categoria: categoria)
        }
        .avisoDeNoBorrar($motivoDeNoBorrar)
        .preguntarAntes(preguntaDeCategoria, mostrando: $confirmandoBorrado) {
            if let id = categoriaPorBorrar { Borrador.borrar(.categoria(id, pasarA: nil), en: contexto) }
        }
    }

    /// Una categoría sin transacciones se borra (con sus reglas y su presupuesto) tras
    /// preguntar. Si las tiene, antes se elige a cuál pasan.
    private func borrar(_ categoria: CategoriaGuardada) {
        let id = categoria.id
        let efecto = Borrador.efecto(de: .categoria(id, pasarA: nil), en: contexto)
        switch efecto.impedimento {
        case nil:
            categoriaPorBorrar = id
            preguntaDeCategoria = .categoria(
                categoria.nombre, reglas: efecto.reglas.count, presupuestos: efecto.presupuestos.count)
            confirmandoBorrado = true
        case .categoriaConTransacciones(let cuantas):
            reasignando = CategoriaPorBorrar(
                id: id, nombre: categoria.nombre, esIngreso: categoria.esIngreso, transacciones: cuantas)
        case let impedimento?:
            motivoDeNoBorrar = Borrador.texto(impedimento)
        }
    }

    private func seccion(_ titulo: String, _ lista: [CategoriaGuardada]) -> some View {
        Section(titulo) {
            ForEach(lista) { categoria in
                Button {
                    editando = categoria
                } label: {
                    HStack(spacing: 12) {
                        IconoCategoria(icono: categoria.icono, color: categoria.color, tamano: 30)
                            .opacity(categoria.oculta ? 0.4 : 1)
                        Text(categoria.nombre)
                            .foregroundStyle(categoria.oculta ? .secondary : .primary)
                        Spacer()
                        if categoria.oculta {
                            Text("Oculta")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions {
                    // Sin papel de «destructivo»: si tiene transacciones, la fila no se va todavía.
                    Button("Borrar") { borrar(categoria) }
                        .tint(.red)
                    Button(categoria.oculta ? "Mostrar" : "Ocultar") {
                        categoria.oculta.toggle()
                        contexto.guardar()
                    }
                    .tint(.gray)
                }
            }
        }
    }
}

/// Lo que hace falta saber de una categoría para borrarla, sin sujetar el dato del almacén.
struct CategoriaPorBorrar: Identifiable {
    let id: UUID
    let nombre: String
    let esIngreso: Bool
    let transacciones: Int
}

/// Antes de borrar una categoría con transacciones se elige a cuál pasan (TRD).
struct HojaPasarTransacciones: View {
    let categoria: CategoriaPorBorrar

    @Environment(\.dismiss) private var cerrar
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @State private var destino: UUID?
    /// Lo que se borra cuando esta hoja ya se ha cerrado.
    @State private var porBorrar: Borrable?

    private var candidatas: [CategoriaGuardada] {
        categorias.filter { $0.id != categoria.id && $0.esIngreso == categoria.esIngreso && !$0.oculta }
    }

    static func explicacion(nombre: String, transacciones: Int) -> String {
        let cuantas = transacciones == 1 ? "una transacción, que pasará" : "\(transacciones) transacciones, que pasarán"
        return "«\(nombre)» tiene \(cuantas) a la categoría que elijas, junto con sus reglas. "
            + "Si tenía un presupuesto, se borra."
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Pasan a", selection: $destino) {
                        Text("Elige una categoría").tag(UUID?.none)
                        ForEach(candidatas) { candidata in
                            Text(candidata.nombre).tag(UUID?.some(candidata.id))
                        }
                    }
                } footer: {
                    Text(Self.explicacion(nombre: categoria.nombre, transacciones: categoria.transacciones))
                }
            }
            .navigationTitle("Borrar categoría")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { cerrar() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Borrar") {
                        porBorrar = .categoria(categoria.id, pasarA: destino)
                        cerrar()
                    }
                    .disabled(destino == nil)
                }
            }
            .borraAlSalir(porBorrar)
        }
        .presentationDetents([.medium])
    }
}
