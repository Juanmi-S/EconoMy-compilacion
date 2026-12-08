import Charts
import EconoMyCore
import SwiftData
import SwiftUI

/// Pestaña Inicio: patrimonio, mes en curso, cuentas y avisos (PRD, INI-1 e INI-2).
struct VistaInicio: View {
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query private var movimientos: [MovimientoGuardado]
    @Query private var categorias: [CategoriaGuardada]
    @Query private var presupuestos: [PresupuestoGuardado]
    @Query private var activos: [ActivoGuardado]
    @Query private var operaciones: [OperacionGuardada]
    @Query private var precios: [PrecioGuardado]
    @Query(sort: \MetaGuardada.nombre) private var metas: [MetaGuardada]
    @Query private var ajustesRecurrentes: [AjusteRecurrenteGuardado]
    @AppStorage(FondoGuardado.claveCuenta) private var cuentaFondo = ""
    @AppStorage(FondoGuardado.claveMeses) private var mesesFondo = 6
    @AppStorage("ultimaCopia") private var ultimaCopia: Double = 0
    @AppStorage("guiaAtajoDescartada") private var guiaAtajoDescartada = false
    @State private var memoria = Memoria<CalculosInicio>()
    @State private var creando = false

    var body: some View {
        let leido = loGuardado
        let pendientes = leido.pendientes
        let sinApplePay = leido.sinApplePay
        // Los cálculos de la pantalla, repetidos solo si han cambiado los datos o el día.
        let calculos = CalculosInicio.de(leido, cuentaFondo: cuentaFondo, mesesFondo: mesesFondo, memoria: memoria)
        let datos = calculos.datos

        NavigationStack {
            List {
                Section {
                    CabeceraPatrimonio(patrimonio: datos.patrimonio, evolucion: datos.evolucion)
                }

                if pendientes > 0 {
                    Section {
                        NavigationLink {
                            VistaPorRevisar()
                        } label: {
                            EtiquetaDeFila(simbolo: "tray.full") {
                                Text(pendientes == 1 ? "1 transacción por revisar" : "\(pendientes) transacciones por revisar")
                            }
                        }
                    }
                }

                if sinApplePay && !guiaAtajoDescartada {
                    Section {
                        NavigationLink {
                            VistaGuiaAtajo()
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Configura Apple Pay automático")
                                    Text("Tus pagos se apuntarán solos")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "wave.3.right.circle")
                            }
                        }
                        .swipeActions {
                            Button("Ocultar") { guiaAtajoDescartada = true }
                        }
                    }
                }

                Section {
                    ResumenDelMes(actual: datos.resumenActual)
                } header: {
                    Text(Formato.mes(datos.resumenActual.mes))
                } footer: {
                    Text(pieDelMes(datos))
                }

                SeccionPresupuestos(estados: calculos.presupuestos, categorias: categorias)

                if calculos.hayRecurrentes {
                    SeccionProximosPagos(proximos: calculos.proximos, categorias: categorias)
                }

                SeccionMetas(fondo: calculos.fondo, metas: calculos.metas)

                Section("Cuentas") {
                    ForEach(cuentas.filter { !$0.archivada && !$0.compartida }) { cuenta in
                        NavigationLink {
                            if cuenta.tipo == .inversion {
                                VistaCartera(cuentaID: cuenta.id)
                            } else {
                                VistaDetalleCuenta(cuenta: cuenta)
                            }
                        } label: {
                            FilaCuenta(cuenta: cuenta, saldo: datos.saldos[cuenta.id] ?? 0)
                        }
                    }
                }

                let compartidas = cuentas.filter { !$0.archivada && $0.compartida }
                if !compartidas.isEmpty {
                    Section {
                        ForEach(compartidas) { cuenta in
                            NavigationLink {
                                VistaCuentaCompartida(cuenta: cuenta)
                            } label: {
                                FilaCuenta(cuenta: cuenta, saldo: datos.saldos[cuenta.id] ?? 0)
                            }
                        }
                    } header: {
                        Text("Compartidas")
                    } footer: {
                        Text("No suman a tu patrimonio: lo que aportas ya cuenta como gasto tuyo.")
                    }
                }
            }
            .listSectionSpacing(.compact)
            .navigationTitle("Inicio")
            .tituloDePantalla(principal: true)
            .toolbar {
                // Apuntar un gasto sin salir de Inicio (paso 7.6).
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Añadir transacción", systemImage: "plus") { creando = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // El aviso de la copia de seguridad está en Ajustes: aquí, solo un punto.
                    NavigationLink {
                        VistaAjustes()
                    } label: {
                        Image(systemName: "gearshape")
                            .overlay(alignment: .topTrailing) {
                                if copiaPendiente {
                                    Circle()
                                        .fill(Color.accentColor)
                                        .frame(width: 8, height: 8)
                                        .offset(x: 3, y: -3)
                                }
                            }
                    }
                    .accessibilityLabel(copiaPendiente ? "Ajustes, copia de seguridad pendiente" : "Ajustes")
                }
            }
            .sheet(isPresented: $creando) {
                FormularioMovimiento(movimiento: nil)
            }
        }
    }

    /// Lo que la pantalla lee del almacén.
    private var loGuardado: CalculosInicio.Guardado {
        CalculosInicio.Guardado(
            cuentas: cuentas, movimientos: movimientos, categorias: categorias, presupuestos: presupuestos,
            activos: activos, operaciones: operaciones, precios: precios, metas: metas, ajustes: ajustesRecurrentes)
    }

    private var copiaPendiente: Bool {
        !movimientos.isEmpty && Date.now.timeIntervalSince1970 - ultimaCopia > 7 * 24 * 3600
    }

    /// «Tasa de ahorro: 22 %. En noviembre gastaste 1672,18 €.»
    private func pieDelMes(_ datos: DatosInicio) -> String {
        let tasa = datos.resumenActual.tasaDeAhorro.map(Formato.porcentaje) ?? "—"
        return "Tasa de ahorro: \(tasa). En \(Formato.nombreMes(datos.resumenAnterior.mes)) gastaste \(Formato.dinero(datos.resumenAnterior.gastos))."
    }
}
