import EconoMyCore
import SwiftData
import SwiftUI

struct VistaCuentas: View {
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query private var movimientos: [MovimientoGuardado]
    @Query private var activos: [ActivoGuardado]
    @Query private var operaciones: [OperacionGuardada]
    @Query private var precios: [PrecioGuardado]
    @State private var editando: CuentaGuardada?
    @State private var creando = false
    /// Los saldos, que no se repiten mientras no cambien los datos (ver `CalculosCuentas.de`).
    @State private var memoria = Memoria<CalculosCuentas>()

    var body: some View {
        let saldos = CalculosCuentas.de(
            cuentas: cuentas, movimientos: movimientos, activos: activos, operaciones: operaciones,
            precios: precios, memoria: memoria).saldos
        let activas = cuentas.filter { !$0.archivada }
        let archivadas = cuentas.filter(\.archivada)

        List {
            Section {
                ForEach(activas) { cuenta in
                    fila(cuenta, saldos: saldos)
                }
            } footer: {
                Text("Toca una cuenta para cambiar su saldo de partida o sus tarjetas.")
            }
            if !archivadas.isEmpty {
                Section("Archivadas") {
                    ForEach(archivadas) { cuenta in
                        fila(cuenta, saldos: saldos)
                    }
                }
            }
        }
        .navigationTitle("Cuentas y tarjetas")
        .tituloDePantalla()
        .toolbar {
            Button {
                creando = true
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("Nueva cuenta")
        }
        .sheet(item: $editando) { cuenta in
            FormularioCuenta(cuenta: cuenta)
        }
        .sheet(isPresented: $creando) {
            FormularioCuenta(cuenta: nil)
        }
    }

    private func fila(_ cuenta: CuentaGuardada, saldos: [UUID: Decimal]) -> some View {
        Button {
            editando = cuenta
        } label: {
            FilaCuenta(cuenta: cuenta, saldo: saldos[cuenta.id] ?? 0)
        }
        .buttonStyle(.plain)
    }
}
