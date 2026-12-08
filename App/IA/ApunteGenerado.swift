import EconoMyCore
import Foundation
import FoundationModels

@Generable
struct ApunteGenerado {
    @Guide(description: "El importe tal como aparece en la frase, por ejemplo 45 o 12,50. Vacío si la frase no dice importe.")
    var importe: String
    @Guide(description: "true si es un ingreso (nómina, me han pagado, me han devuelto); false si es un gasto")
    var esIngreso: Bool
    @Guide(description: "Fecha en formato AAAA-MM-DD calculada a partir de hoy (ayer, el lunes, el día 3...). Hoy si no se dice.")
    var fecha: String
    @Guide(description: "Comercio o concepto, breve y con mayúscula inicial, sin el importe ni la fecha")
    var comercio: String
    @Guide(description: "Una de las categorías posibles, escrita igual, o vacío si ninguna encaja")
    var categoria: String
    @Guide(description: "Una de las cuentas posibles si la frase la menciona, escrita igual; si no, vacío")
    var cuenta: String
}
