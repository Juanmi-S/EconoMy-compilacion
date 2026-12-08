import EconoMyCore
import SwiftData
import SwiftUI

/// Los presupuestos de un mes: cuánto llevas de cada límite (PRD, PRE-1).
struct VistaPresupuestos: View {
    @Query private var presupuestos: [PresupuestoGuardado]
    @Query private var cuentas: [CuentaGuardada]
    @Query private var movimientos: [MovimientoGuardado]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @State private var mes: Mes
    @State private var edicion: EdicionPresupuesto?
    /// El cálculo, que no se repite mientras no cambien los datos (ver `CalculosPresupuestos.de`).
    @State private var memoria = Memoria<CalculosPresupuestos>()

    init(mes: Mes = Mes(contiene: .now)) {
        _mes = State(initialValue: mes)
    }

    var body: some View {
        let calculos = CalculosPresupuestos.de(
            cuentas: cuentas, movimientos: movimientos, categorias: categorias, presupuestos: presupuestos,
            mes: mes, memoria: memoria)
        let estados = calculos.estados
        let primerMes = calculos.primerMes

        List {
            if presupuestos.isEmpty {
                ContentUnavailableView {
                    Label("Sin presupuestos", systemImage: "chart.bar.doc.horizontal")
                } description: {
                    Text("Ponle un límite al mes a una categoría y recibirás un aviso al llegar al 80 % y al 100 %.")
                } actions: {
                    Button("Añadir presupuesto") { edicion = .nuevo }
                        .buttonStyle(.principal)
                }
                .listRowBackground(Color.clear)
            } else {
                Section {
                    CabeceraPresupuestos(mes: $mes, primerMes: primerMes, estados: estados)
                }
                Section {
                    ForEach(estados) { estado in
                        Button {
                            if let guardado = presupuestos.first(where: { $0.id == estado.presupuesto.id }) {
                                edicion = .editar(guardado)
                            }
                        } label: {
                            FilaPresupuesto(
                                estado: estado,
                                categoria: categorias.first { $0.id == estado.presupuesto.categoriaID },
                                mesTerminado: mes < Mes(contiene: .now))
                        }
                        .tint(.primary)
                    }
                } footer: {
                    Text("Recibirás un aviso al llegar al 80 % y al 100 % de cada uno, una vez al mes. Toca uno para cambiar su límite.")
                }
            }
        }
        .navigationTitle("Presupuestos")
        .tituloDePantalla()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { edicion = .nuevo } label: {
                    Label("Añadir presupuesto", systemImage: "plus")
                }
            }
        }
        .sheet(item: $edicion) { edicion in
            FormularioPresupuesto(edicion: edicion)
        }
    }
}

/// Mes, lo que llevas en total y su barra.
private struct CabeceraPresupuestos: View {
    @Binding var mes: Mes
    let primerMes: Mes
    let estados: [EstadoPresupuesto]

    var body: some View {
        let gastado = estados.reduce(Decimal(0)) { $0 + $1.gastado }
        let limite = estados.reduce(Decimal(0)) { $0 + $1.limite }
        VStack(alignment: .leading, spacing: 10) {
            FlechasDePeriodo(
                titulo: Formato.mes(mes), hayAnterior: mes > primerMes, haySiguiente: mes < Mes(contiene: .now),
                anterior: { mes = mes.anterior }, siguiente: { mes = mes.siguiente })

            Text("\(mes < Mes(contiene: .now) ? "Gastaste" : "Llevas") \(Formato.dinero(gastado)) de \(Formato.dinero(limite)) en \(estados.count == 1 ? "1 categoría" : "\(estados.count) categorías")")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            BarraPresupuesto(fraccion: limite > 0 ? gastado / limite : 0)
        }
        .padding(.vertical, 4)
    }
}
