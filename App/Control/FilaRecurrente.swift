import EconoMyCore
import SwiftData
import SwiftUI

struct FilaRecurrente: View {
    let recurrente: Recurrente
    let categoria: CategoriaGuardada?
    /// En la lista completa se dice cada cuánto se cobra; en Inicio basta con cuándo.
    var conPeriodicidad = true

    var body: some View {
        FilaAdaptable {
            HStack(spacing: 12) {
                IconoCategoria(icono: categoria?.icono ?? "repeat", color: categoria?.color ?? "#8E8E93", tamano: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(recurrente.comercio)
                        .dosLineasSalvoConLetraGrande()
                    Text(subtitulo)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } cifra: {
            Text(Formato.dinero(recurrente.importe))
                .monospacedDigit()
                .foregroundStyle(recurrente.esIngreso ? Estilo.ingreso : Color.primary)
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitulo: String {
        let cuando = Formato.proximoDia(recurrente.proximaFecha)
        guard conPeriodicidad else { return cuando }
        return "Próximo: \(cuando.lowercased()) · \(recurrente.periodicidad.texto)"
    }
}
