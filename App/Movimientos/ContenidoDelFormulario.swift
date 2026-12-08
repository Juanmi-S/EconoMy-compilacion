import EconoMyCore
import Foundation

/// Lo que hay escrito en el formulario de una transacción. Se apunta al abrirlo y se compara
/// al cerrarlo: si ha cambiado, «Cancelar» pregunta antes de perderlo (paso 7.6).
struct ContenidoDelFormulario: Equatable {
    var importe = ""
    var tipo = FormularioMovimiento.Tipo.gasto
    var fecha = Date.now
    var cuentaID: UUID?
    var destinoID: UUID?
    var categoriaID: UUID?
    var comercio = ""
    var nota = ""
    var aportante: Aportante?
    var frase = ""

    /// `true` si `otro` no dice lo mismo. Unos espacios de más no son un cambio.
    func haCambiado(a otro: ContenidoDelFormulario) -> Bool {
        sinEspacios != otro.sinEspacios
    }

    private var sinEspacios: ContenidoDelFormulario {
        var copia = self
        copia.importe = importe.trimmingCharacters(in: .whitespacesAndNewlines)
        copia.comercio = comercio.trimmingCharacters(in: .whitespacesAndNewlines)
        copia.nota = nota.trimmingCharacters(in: .whitespacesAndNewlines)
        copia.frase = frase.trimmingCharacters(in: .whitespacesAndNewlines)
        return copia
    }
}
