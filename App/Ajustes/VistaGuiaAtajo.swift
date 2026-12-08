import EconoMyCore
import SwiftData
import SwiftUI

/// Guía para crear la automatización de Atajos que apunta los pagos con Apple Pay (PRD, SEG-3).
struct VistaGuiaAtajo: View {
    // Solo el último pago con Apple Pay.
    @Query(Consultas.ultima(conOrigen: .applePay)) private var movimientos: [MovimientoGuardado]
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]

    static let pasos: [(String, String)] = [
        ("Abre Atajos", "Ve a la pestaña Automatización y pulsa + para crear una automatización nueva."),
        ("Elige «Transacción»", "Marca las tarjetas con las que pagas y deja todas las categorías. Elige «Ejecutar inmediatamente»."),
        ("Crea el atajo", "Pulsa «Nuevo atajo en blanco» y añade la acción «Registrar pago en EconoMy»."),
        ("Pasa los datos del pago", "En Importe, Comercio y Tarjeta elige la variable de la entrada del atajo que corresponde a cada uno."),
        ("Pruébalo", "Paga algo con Apple Pay: el gasto aparecerá en Transacciones → Por revisar."),
    ]

    var body: some View {
        let ultimoPago = movimientos.first { $0.origen == .applePay }
        let sinTarjeta = cuentas.filter { !$0.archivada && $0.tarjetas.isEmpty }

        List {
            Section {
                Text("Con esta automatización, cada pago con Apple Pay en una tienda se apunta solo, sin abrir la app. Las compras online, los recibos y los Bizum entran con el extracto del banco.")
                    .foregroundStyle(.secondary)
            }

            Section("Pasos") {
                PasosDelAtajo()
            }

            Section("Estado") {
                if let ultimoPago {
                    LabeledContent("Último pago recibido", value: Formato.fechaCorta(ultimoPago.fecha))
                } else {
                    Label("Aún no ha llegado ningún pago", systemImage: "hourglass")
                        .foregroundStyle(.secondary)
                }
                if !sinTarjeta.isEmpty {
                    NavigationLink {
                        VistaCuentas()
                    } label: {
                        Label(
                            "\(sinTarjeta.map(\.nombre).joined(separator: ", ")) sin tarjeta asociada: sus pagos quedarán sin cuenta.",
                            systemImage: "exclamationmark.triangle.fill")
                    }
                }
            }
        }
        .navigationTitle("Apple Pay automático")
        .tituloDePantalla()
    }
}

/// Los pasos numerados y el botón que abre Atajos. Aparte, porque la configuración inicial
/// los enseña también en su último paso.
struct PasosDelAtajo: View {
    @Environment(\.openURL) private var abrir
    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde
    @ScaledMetric(relativeTo: .headline) private var tamanoDelNumero: CGFloat = 28

    var body: some View {
        ForEach(Array(VistaGuiaAtajo.pasos.enumerated()), id: \.offset) { indice, paso in
            HStack(alignment: .top, spacing: 14) {
                Text("\(indice + 1)")
                    .font(.headline)
                    .foregroundStyle(ColorAcento.textoSobreRelleno)
                    .frame(width: tamanoDelNumero, height: tamanoDelNumero)
                    .background(acento.relleno, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(paso.0).font(.headline)
                    Text(paso.1).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
        Button {
            if let url = URL(string: "shortcuts://") { abrir(url) }
        } label: {
            Label("Abrir Atajos", systemImage: "arrow.up.forward.app")
        }
    }
}
