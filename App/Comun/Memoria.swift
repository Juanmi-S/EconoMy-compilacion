/// Recuerda el último cálculo caro de una pantalla y lo reutiliza mientras no cambien los datos
/// de los que depende (su `Firma`). Así, escribir en el buscador o abrir un menú no vuelve a
/// recorrer todas las transacciones.
///
/// No es observable a propósito: guardar un resultado no hace que la vista se vuelva a dibujar.
@MainActor
final class Memoria<Valor> {
    private var firma: Int?
    private var valor: Valor?

    func valor(firma nueva: Int, calcular: () -> Valor) -> Valor {
        if nueva == firma, let valor { return valor }
        let calculado = calcular()
        firma = nueva
        valor = calculado
        return calculado
    }
}
