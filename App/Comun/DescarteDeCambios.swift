import SwiftUI

/// Evita que un formulario pierda lo escrito sin preguntar: con algo tocado, la hoja no se cierra
/// al deslizarla y «Cancelar» pregunta antes de descartarlo. Sin cambios, todo cierra como siempre.
///
/// Cada formulario apunta cómo estaba al abrirse, compara con lo que hay ahora y pasa aquí el
/// resultado. «Cancelar» llama a `cancelar(hayCambios:preguntando:cerrar:)`.
@MainActor
struct DescarteDeCambios: ViewModifier {
    let hayCambios: Bool
    /// `true` en un alta; `false` al editar algo que ya existía.
    let esNuevo: Bool
    @Binding var preguntando: Bool
    let cerrar: () -> Void
    /// Otra pregunta en lugar de la de siempre (`nil`: la de un alta o la de una edición).
    var pregunta: String?

    /// La pregunta de un alta. La de una edición es la de `FormularioMovimiento`.
    static let preguntaAlDescartarNueva = "¿Descartar lo que has escrito?"
    static let preguntaAlDescartarCambios = FormularioMovimiento.preguntaAlDescartarCambios

    /// Qué hace «Cancelar».
    enum Accion: Equatable {
        case cerrar, preguntar
    }

    /// Con algo que perder, «Cancelar» pregunta; si no, cierra.
    static func accionAlCancelar(hayCambios: Bool) -> Accion {
        hayCambios ? .preguntar : .cerrar
    }

    /// `true` si lo de ahora no es lo que había al abrir. Con la foto aún sin tomar (el formulario
    /// no ha terminado de aparecer), no hay nada que perder.
    static func hayCambios<Contenido: Equatable>(inicial: Contenido?, actual: Contenido) -> Bool {
        guard let inicial else { return false }
        return inicial != actual
    }

    /// El botón «Cancelar» del formulario.
    static func cancelar(hayCambios: Bool, preguntando: Binding<Bool>, cerrar: () -> Void) {
        switch accionAlCancelar(hayCambios: hayCambios) {
        case .preguntar: preguntando.wrappedValue = true
        case .cerrar: cerrar()
        }
    }

    func body(content: Content) -> some View {
        content
            // Con algo escrito, la hoja no se cierra al deslizarla: se cierra con «Cancelar»,
            // que pregunta antes de perderlo.
            .interactiveDismissDisabled(hayCambios)
            .confirmationDialog(
                pregunta ?? (esNuevo ? Self.preguntaAlDescartarNueva : Self.preguntaAlDescartarCambios),
                isPresented: $preguntando, titleVisibility: .visible
            ) {
                Button(esNuevo ? "Descartar" : "Descartar los cambios", role: .destructive) { cerrar() }
                Button("Seguir editando", role: .cancel) {}
            }
    }
}

extension View {
    /// Pregunta antes de cerrar el formulario si `hayCambios`. `preguntando` es el estado que
    /// «Cancelar» enciende con `DescarteDeCambios.cancelar`.
    func descarteDeCambios(
        hayCambios: Bool, esNuevo: Bool, preguntando: Binding<Bool>, pregunta: String? = nil,
        cerrar: @escaping () -> Void
    ) -> some View {
        modifier(DescarteDeCambios(
            hayCambios: hayCambios, esNuevo: esNuevo, preguntando: preguntando, cerrar: cerrar, pregunta: pregunta))
    }
}
