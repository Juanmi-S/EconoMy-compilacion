import EconoMyCore
import SwiftData
import SwiftUI

/// Cuenta compartida con la pareja (DESIGN.md): saldo y mes en el mismo bloque, lo que aporta
/// cada uno en una barra, las aportaciones se registran desde el +, cinco categorías de gasto
/// como mucho y las transacciones del mes en su propia pantalla.
///
/// Esta es la pantalla que apila Inicio, y solo lleva la cuenta y el mes: cada vez que Inicio se
/// redibuja se crea otra, igual a la anterior, y SwiftUI no toca lo que hay debajo. La consulta
/// de las transacciones se crea en un `init` y va en `ContenidoDeCuentaCompartida`: una pantalla
/// intermedia con una consulta creada en su `init` nunca es igual a la anterior, y con otra
/// pantalla abierta encima fue lo que dejó colgada la cartera (auditoría, A-A1).
struct VistaCuentaCompartida: View {
    let cuenta: CuentaGuardada
    var mes: Mes = Mes(contiene: .now)

    var body: some View {
        ContenidoDeCuentaCompartida(cuenta: cuenta, mes: mes)
    }
}

private struct ContenidoDeCuentaCompartida: View {
    let cuenta: CuentaGuardada

    @Query(sort: \MovimientoGuardado.fecha, order: .reverse) private var movimientos: [MovimientoGuardado]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @State private var mes: Mes
    @State private var memoria = Memoria<CalculosCuentaCompartida>()
    @State private var registrando: Aportante?
    @State private var editandoCuenta = false
    /// La cuenta, cuando se ha pedido eliminarla desde su formulario: se borra al salir de esta ficha.
    @State private var porBorrar: Borrable?
    @Environment(\.dismiss) private var cerrar

    init(cuenta: CuentaGuardada, mes: Mes) {
        self.cuenta = cuenta
        _mes = State(initialValue: mes)
        // Solo las de esta cuenta: el saldo y el resumen no miran las de las demás (lo que se
        // aporta desde otra cuenta es un gasto de esa otra cuenta y aquí entra como ingreso).
        _movimientos = Query(filter: Consultas.deLaCuenta(cuenta.id), sort: \MovimientoGuardado.fecha, order: .reverse)
    }

    var body: some View {
        let calculos = CalculosCuentaCompartida.de(
            cuenta: cuenta, mes: mes, movimientos: movimientos, categorias: categorias, memoria: memoria)
        let resumen = calculos.resumen
        let saldo = calculos.saldo
        let enElMes = calculos.enElMes
        let categoriasPorID = Dictionary(categorias.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })

        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Saldo de la cuenta")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(Formato.dinero(saldo))
                        .font(.title.weight(.semibold))
                        .monospacedDigit()
                    Text("Compartida con tu pareja · no suma a tu patrimonio")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                FlechasDePeriodo(
                    titulo: Formato.mes(mes), haySiguiente: mes < Mes(contiene: .now),
                    anterior: { mes = mes.anterior }, siguiente: { mes = mes.siguiente })
            }

            Section {
                BarraReparto(
                    propia: resumen.aportacionPropia, pareja: resumen.aportacionPareja,
                    fraccionPropia: Formato.doble(resumen.fraccionPropia))
            } header: {
                Text("Aportaciones")
            } footer: {
                Text(resumen.esFijo
                     ? "Reparto fijo acordado: \(Formato.porcentaje(resumen.fraccionPropia)) para ti. Para registrar una aportación, pulsa +."
                     : "El reparto sale de lo que aporta cada uno; sin aportaciones, a medias. Para registrar una aportación, pulsa +.")
            }

            Section {
                if resumen.gastos.isEmpty {
                    Text("Sin gastos este mes").foregroundStyle(.secondary)
                }
                ForEach(resumen.gastos.prefix(5)) { gasto in
                    let categoria = gasto.categoriaID.flatMap { categoriasPorID[$0] }
                    FilaAdaptable {
                        HStack(spacing: 12) {
                            IconoCategoria(
                                icono: categoria?.icono ?? "questionmark",
                                color: categoria?.color ?? "#8E8E93",
                                tamano: 28)
                            Text(categoria?.nombre ?? "Sin categoría")
                        }
                    } cifra: {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(Formato.dinero(gasto.total)).monospacedDigit()
                            Text("Tu parte: \(Formato.dinero(gasto.tuParte))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Gastos de la cuenta")
            } footer: {
                if !resumen.gastos.isEmpty {
                    let otras = resumen.gastos.count - 5
                    Text("Total \(Formato.dinero(resumen.totalGastos)) · tu parte \(Formato.dinero(resumen.tuParte))."
                         + (otras > 0 ? " Incluye \(otras == 1 ? "otra categoría" : "otras \(otras) categorías")." : ""))
                }
            }

            if enElMes > 0 {
                Section {
                    NavigationLink {
                        VistaTransaccionesDeCuenta(cuenta: cuenta, mes: mes)
                    } label: {
                        Text(enElMes == 1 ? "Ver la transacción de \(Formato.nombreMes(mes))"
                             : "Ver las \(enElMes) transacciones de \(Formato.nombreMes(mes))")
                    }
                }
            }
        }
        .listSectionSpacing(.compact)
        .navigationTitle(cuenta.nombre)
        .tituloDePantalla()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Tu aportación", systemImage: "arrow.down.to.line") { registrando = .yo }
                    Button("Aportación de tu pareja", systemImage: "person.fill.badge.plus") { registrando = .pareja }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Registrar una aportación")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Editar") { editandoCuenta = true }
            }
        }
        .sheet(isPresented: Binding(get: { registrando != nil }, set: { if !$0 { registrando = nil } })) {
            if let registrando {
                FormularioAportacion(compartida: cuenta, aportante: registrando)
            }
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
