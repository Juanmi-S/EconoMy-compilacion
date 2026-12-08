import EconoMyCore
import SwiftData
import SwiftUI

/// Pagos recurrentes y suscripciones: los que la app detecta sola (PRD, CAP-5) como el usuario
/// los ha dejado. Se puede corregir uno, descartarlo («no es recurrente») o añadir uno a mano.
struct VistaPagosRecurrentes: View {
    @Environment(\.modelContext) private var contexto
    @Query private var cuentas: [CuentaGuardada]
    @Query private var movimientos: [MovimientoGuardado]
    @Query private var categorias: [CategoriaGuardada]
    @Query private var ajustes: [AjusteRecurrenteGuardado]
    @AppStorage(AvisosDeControl.claveAvisarPagos) private var avisar = true
    @State private var sinPermiso = false
    @State private var edicion: EdicionRecurrente?
    /// El cálculo, que no se repite mientras no cambien los datos (ver `CalculosRecurrentes.de`).
    @State private var memoria = Memoria<CalculosRecurrentes>()
    /// El pago añadido a mano que se va a borrar, una vez que el usuario lo confirme.
    @State private var recurrentePorBorrar: Recurrente?
    @State private var preguntaDeRecurrente: PreguntaDeBorrado?
    @State private var confirmandoBorrado = false

    /// Uno que el usuario descartó, para poder recuperarlo.
    private struct Descartado: Identifiable {
        /// El del ajuste que lo descarta.
        let id: UUID
        let recurrente: Recurrente
    }

    var body: some View {
        let decididos = ajustes.map(\.nucleo)
        let calculos = CalculosRecurrentes.de(
            cuentas: cuentas, movimientos: movimientos, categorias: categorias, ajustes: ajustes, memoria: memoria)
        let porID = calculos.porID
        let grupos = calculos.grupos
        let descartados = calculos.descartados.map { Descartado(id: $0.ajuste.id, recurrente: $0.recurrente) }

        List {
            if grupos.estaVacio {
                ContentUnavailableView {
                    Label("Aún no hay pagos recurrentes", systemImage: "repeat")
                } description: {
                    Text("Aparecerán solos cuando un mismo pago se repita tres veces: recibos, alquiler, suscripciones… También puedes añadir uno a mano.")
                } actions: {
                    Button("Añadir pago recurrente") { edicion = .nuevo }
                        .buttonStyle(.principal)
                }
                .listRowBackground(Color.clear)
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Tus pagos recurrentes suman")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("\(Formato.dinero(grupos.pagosAlMes)) al mes")
                            .font(.title.weight(.semibold))
                            .monospacedDigit()
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
                if !grupos.suscripciones.isEmpty {
                    Section("Suscripciones") { filas(grupos.suscripciones, detectados: porID) }
                }
                if !grupos.recibos.isEmpty {
                    Section("Recibos y otros pagos") { filas(grupos.recibos, detectados: porID) }
                }
                Section {
                    Toggle("Avisarme dos días antes de cada pago", isOn: $avisar)
                } footer: {
                    Text("La app los detecta cuando un mismo pago se repite. No cuentan las compras en tiendas ni las transferencias entre tus cuentas. Toca uno para corregirlo o para decir que no es recurrente.")
                }
                if !grupos.ingresos.isEmpty {
                    Section("Ingresos") { filas(grupos.ingresos, detectados: porID) }
                }
            }
            if !descartados.isEmpty {
                Section {
                    ForEach(descartados) { descartado in
                        FilaAdaptable {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(descartado.recurrente.comercio)
                                    .unaLineaSalvoConLetraGrande()
                                Text("\(Formato.dinero(descartado.recurrente.importe)) · \(descartado.recurrente.periodicidad.texto)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        } cifra: {
                            Button("Recuperar") {
                                PagosRecurrentes.recuperar(descartado.id, en: contexto)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Recuperar \(descartado.recurrente.comercio)")
                        }
                    }
                } header: {
                    Text("Descartados")
                } footer: {
                    Text("Dijiste que no son recurrentes: no salen en la lista ni en Inicio, y no se avisa de ellos.")
                }
            }
        }
        .navigationTitle("Pagos recurrentes")
        .tituloDePantalla()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { edicion = .nuevo } label: {
                    Label("Añadir pago recurrente", systemImage: "plus")
                }
            }
        }
        .sheet(item: $edicion) { edicion in
            FormularioRecurrente(edicion: edicion)
        }
        .onChange(of: decididos) {
            // Lo descartado, corregido o añadido cambia de qué pagos hay que avisar.
            Task { await AvisosDeControl.programarPagos(contexto: contexto) }
        }
        .onChange(of: avisar) { _, nuevo in
            Task {
                // Si iOS no deja avisar, el interruptor no se queda encendido en falso.
                if nuevo, !(await Recordatorios.pedirPermiso()) {
                    avisar = false
                    sinPermiso = true
                    return
                }
                await AvisosDeControl.programarPagos(contexto: contexto)
            }
        }
        .preguntarAntes(preguntaDeRecurrente, mostrando: $confirmandoBorrado) {
            if let recurrente = recurrentePorBorrar { PagosRecurrentes.descartar(recurrente, en: contexto) }
        }
        .alert("Avisos", isPresented: $sinPermiso) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(Avisos.sinPermiso)
        }
    }

    /// Cada fila abre el formulario, con el pago tal como lo detecta la app al lado (lo que
    /// hace falta para saber qué ha cambiado el usuario). Deslizando se descarta.
    private func filas(_ recurrentes: [Recurrente], detectados: [String: Recurrente]) -> some View {
        ForEach(recurrentes) { recurrente in
            Button {
                edicion = .existente(recurrente, detectado: recurrente.esManual ? nil : detectados[recurrente.id])
            } label: {
                FilaRecurrente(recurrente: recurrente, categoria: categorias.first { $0.id == recurrente.categoriaID })
            }
            .tint(.primary)
            .swipeActions {
                // Sin `role: .destructive`: es la lista la que quita la fila al cambiar los datos.
                Button(recurrente.esManual ? "Borrar" : "Descartar") {
                    if recurrente.esManual {
                        // Uno a mano no se recupera: antes se pregunta. Uno detectado se descarta y ya.
                        recurrentePorBorrar = recurrente
                        preguntaDeRecurrente = .recurrente(recurrente.comercio)
                        confirmandoBorrado = true
                    } else {
                        PagosRecurrentes.descartar(recurrente, en: contexto)
                    }
                }
                .tint(.red)
            }
        }
    }
}

extension Periodicidad {
    /// «cada mes», para el subtítulo de un pago recurrente.
    var texto: String {
        switch self {
        case .semanal: "cada semana"
        case .mensual: "cada mes"
        case .bimestral: "cada dos meses"
        case .trimestral: "cada tres meses"
        case .semestral: "cada seis meses"
        case .anual: "cada año"
        }
    }
}
