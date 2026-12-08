import EconoMyCore
import SwiftData
import SwiftUI

/// La cuenta del fondo de emergencia y los meses que debe cubrir.
struct FormularioFondo: View {
    @Environment(\.dismiss) private var cerrar
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @AppStorage(FondoGuardado.claveCuenta) private var cuentaFondo = ""
    @AppStorage(FondoGuardado.claveMeses) private var mesesFondo = 6

    var body: some View {
        NavigationStack {
            Form {
                Picker("Cuenta", selection: $cuentaFondo) {
                    Text("Ninguna").tag("")
                    ForEach(cuentas.filter { !$0.archivada && !$0.compartida }) { cuenta in
                        Text(cuenta.nombre).tag(cuenta.id.uuidString)
                    }
                }
                Stepper("Cubrir \(Plural.de(mesesFondo, "mes", "meses"))", value: $mesesFondo, in: 1...24)
            }
            .navigationTitle("Fondo de emergencia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hecho") { cerrar() }
                }
            }
        }
    }
}
