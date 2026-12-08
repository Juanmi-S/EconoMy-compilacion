import EconoMyCore
import SwiftData
import SwiftUI

/// Se ha pagado con Apple Pay con una tarjeta que no es de ninguna cuenta: la app pregunta de
/// cuál es. Al elegirla, la tarjeta queda asociada y sus pagos pasan a esa cuenta.
struct HojaTarjetaSinAsociar: View {
    let tarjeta: TarjetaSinAsociar

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]

    /// Las cuentas que pueden tener una tarjeta: ni archivadas ni el efectivo.
    private var elegibles: [CuentaGuardada] {
        cuentas.filter { !$0.archivada && $0.tipo != .efectivo }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(TarjetasPendientes.explicacion(tarjeta))
                }
                Section("¿De qué cuenta es?") {
                    ForEach(elegibles) { cuenta in
                        Button {
                            if TarjetasPendientes.asociar(tarjeta, a: cuenta.id, en: contexto) { cerrar() }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(cuenta.nombre)
                                    .foregroundStyle(.primary)
                                if !cuenta.entidad.isEmpty {
                                    Text(cuenta.entidad)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityIdentifier("cuenta-para-tarjeta-\(cuenta.nombre)")
                    }
                }
                Section {
                    Button("No preguntar por esta tarjeta") {
                        TarjetasPendientes.noPreguntar(por: tarjeta)
                        cerrar()
                    }
                } footer: {
                    Text("Sus pagos se quedan sin cuenta. Puedes ponérsela a cada uno en Transacciones → Por revisar.")
                }
            }
            .navigationTitle("Tarjeta sin asociar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Ahora no") { cerrar() }
                }
            }
        }
    }
}
