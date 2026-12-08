import Charts
import EconoMyCore
import SwiftData
import SwiftUI

/// Tarjeta de Inicio: los pagos recurrentes de los próximos 7 días.
struct SeccionProximosPagos: View {
    let proximos: [Recurrente]
    let categorias: [CategoriaGuardada]

    var body: some View {
        Section("Próximos 7 días") {
            if proximos.isEmpty {
                Text("Nada previsto esta semana.")
                    .foregroundStyle(.secondary)
            }
            ForEach(proximos.prefix(3)) { recurrente in
                FilaRecurrente(
                    recurrente: recurrente,
                    categoria: categorias.first { $0.id == recurrente.categoriaID },
                    conPeriodicidad: false)
            }
            NavigationLink("Ver pagos recurrentes y suscripciones") {
                VistaPagosRecurrentes()
            }
        }
    }
}
