import EconoMyCore
import SwiftData
import SwiftUI

/// Una operación que se ha pedido borrar, con lo que se pregunta antes.
struct BorradoDeOperacionPedido: Equatable {
    let id: UUID
    let pregunta: PreguntaDeBorrado
}

/// Una operación en una lista: al tocarla se edita y al deslizarla se pide borrarla.
struct FilaOperacionEditable: View {
    let operacion: OperacionGuardada
    let alTocar: () -> Void
    let alPedirBorrado: (BorradoDeOperacionPedido) -> Void

    var body: some View {
        Button(action: alTocar) {
            FilaOperacion(operacion: operacion)
        }
        .tint(.primary)
        .swipeActions {
            // Sin `role: .destructive`: la fila no se va hasta que se confirma.
            Button("Borrar", systemImage: "trash") {
                alPedirBorrado(BorradoDeOperacionPedido(
                    id: operacion.id,
                    pregunta: .operacion(
                        operacion.estado == .pendiente ? "Compra por confirmar" : operacion.tipo.nombre,
                        fecha: Formato.fechaCorta(operacion.fecha))))
            }
            .tint(.red)
        }
    }
}

/// Pregunta antes de borrar la operación pedida y, si no se puede (dejaría una venta sin
/// participaciones), dice por qué.
private struct BorradoDeOperacion: ViewModifier {
    @Binding var pedido: BorradoDeOperacionPedido?

    @Environment(\.modelContext) private var contexto
    @State private var confirmando = false
    /// Lo que se está preguntando. Se queda puesto al cerrar la pregunta, para que su texto
    /// no se vacíe mientras se va.
    @State private var enPantalla: BorradoDeOperacionPedido?
    @State private var aviso: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: pedido) { _, nuevo in
                guard let nuevo else { return }
                enPantalla = nuevo
                confirmando = true
                // Recogido el pedido, se puede volver a pedir borrar la misma operación.
                pedido = nil
            }
            .preguntarAntes(enPantalla?.pregunta, mostrando: $confirmando) {
                guard let id = enPantalla?.id else { return }
                if let impedimento = Borrador.borrar(.operacion(id), en: contexto) {
                    aviso = Borrador.texto(impedimento)
                }
            }
            .alert("No se puede borrar", isPresented: Binding(
                get: { aviso != nil }, set: { if !$0 { aviso = nil } })
            ) {
                Button("Vale", role: .cancel) {}
            } message: {
                Text(aviso ?? "")
            }
    }
}

extension View {
    /// Confirma y hace el borrado de la operación que se ponga en `pedido`.
    func borradoDeOperacion(_ pedido: Binding<BorradoDeOperacionPedido?>) -> some View {
        modifier(BorradoDeOperacion(pedido: pedido))
    }
}

/// Todas las operaciones de un activo. Su ficha enseña solo las últimas (DESIGN.md: cinco y
/// «Ver todas»), para que no haya que pasar decenas de compras hasta llegar al final.
struct VistaOperaciones: View {
    let activo: ActivoGuardado

    @Query(sort: \OperacionGuardada.fecha, order: .reverse) private var operaciones: [OperacionGuardada]
    @State private var editando: OperacionGuardada?
    @State private var creando = false
    @State private var borradoPedido: BorradoDeOperacionPedido?

    /// Cuántas operaciones enseña la ficha del activo.
    static let aLaVista = 5

    /// El enlace de la ficha a esta pantalla; `nil` si en la ficha ya caben todas.
    static func enlace(_ cuantas: Int) -> String? {
        cuantas > aLaVista ? "Ver las \(cuantas) operaciones" : nil
    }

    var body: some View {
        let propias = operaciones.filter { $0.activoID == activo.id }

        List {
            Section {
                ForEach(propias) { operacion in
                    FilaOperacionEditable(
                        operacion: operacion,
                        alTocar: { editando = operacion },
                        alPedirBorrado: { borradoPedido = $0 })
                }
            } header: {
                Text(activo.nombre)
            } footer: {
                Text("Compras, ventas, dividendos y comisiones, de la más reciente a la más antigua.")
            }
        }
        .navigationTitle("Operaciones")
        .tituloDePantalla()
        .toolbar {
            Button("Añadir operación", systemImage: "plus") { creando = true }
        }
        .sheet(item: $editando) { operacion in
            FormularioOperacion(activoID: activo.id, operacion: operacion)
        }
        .sheet(isPresented: $creando) {
            FormularioOperacion(activoID: activo.id, operacion: nil)
        }
        .borradoDeOperacion($borradoPedido)
    }
}
