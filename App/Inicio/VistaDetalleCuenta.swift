import EconoMyCore
import SwiftData
import SwiftUI

/// Una cuenta mes a mes (DESIGN.md): el saldo, el mes con lo que entra y sale, y sus
/// transacciones por día, con el mismo selector que Transacciones.
struct VistaDetalleCuenta: View {
    let cuenta: CuentaGuardada

    @Query(sort: \MovimientoGuardado.fecha, order: .reverse) private var movimientos: [MovimientoGuardado]
    @Query private var categorias: [CategoriaGuardada]
    @State private var mes: Mes
    @State private var editando: MovimientoGuardado?
    @State private var editandoCuenta = false
    /// La cuenta, cuando se ha pedido borrarla desde su formulario: se borra al salir de esta ficha.
    @State private var porBorrar: Borrable?
    @Environment(\.dismiss) private var cerrar

    init(cuenta: CuentaGuardada, mes: Mes = Mes(contiene: .now)) {
        self.cuenta = cuenta
        _mes = State(initialValue: mes)
        // Solo las de esta cuenta: con ellas se calcula su saldo y se enseña cada mes.
        _movimientos = Query(filter: Consultas.deLaCuenta(cuenta.id), sort: \MovimientoGuardado.fecha, order: .reverse)
    }

    var body: some View {
        let propios = movimientos.filter { $0.cuentaID == cuenta.id }
        let saldo = Saldos.saldo(de: cuenta.nucleo, movimientos: propios.map(\.nucleo), al: .now)
        let delMes = propios.filter { mes.contiene($0.fecha) }
        let entradas = delMes.filter { $0.importe > 0 }.reduce(Decimal(0)) { $0 + $1.importe }
        let salidas = delMes.filter { $0.importe < 0 }.reduce(Decimal(0)) { $0 - $1.importe }
        let subtitulo = [cuenta.tipo.nombre, cuenta.entidad].filter { !$0.isEmpty }.joined(separator: " · ")
        let categoriasPorID = Dictionary(categorias.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })

        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Saldo actual")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(Formato.dinero(saldo))
                        .font(.title.weight(.semibold))
                        .monospacedDigit()
                    Text(subtitulo)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }

            Section {
                SelectorDeMes(mes: $mes, entradas: entradas, salidas: salidas)
            }

            if delMes.isEmpty {
                Section {
                    Text("Sin transacciones este mes")
                        .foregroundStyle(.secondary)
                }
            }
            TransaccionesPorDia(movimientos: delMes, categorias: categoriasPorID, editando: $editando)
        }
        .listSectionSpacing(.compact)
        .navigationTitle(cuenta.nombre)
        .tituloDePantalla()
        .toolbar {
            Button("Editar") { editandoCuenta = true }
        }
        .sheet(item: $editando) { movimiento in
            FormularioMovimiento(movimiento: movimiento)
        }
        .sheet(isPresented: $editandoCuenta, onDismiss: {
            // Cerrada la hoja, se sale de la ficha; la cuenta se borra cuando ya no está en pantalla.
            if porBorrar != nil { cerrar() }
        }) {
            FormularioCuenta(cuenta: cuenta, alBorrar: { porBorrar = $0 })
        }
        .borraAlSalir(porBorrar)
    }
}
