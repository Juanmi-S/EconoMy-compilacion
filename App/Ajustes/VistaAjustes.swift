import EconoMyCore
import SwiftData
import SwiftUI

struct VistaAjustes: View {
    @Environment(\.modelContext) private var contexto
    @AppStorage("bloqueoActivado") private var bloqueoActivado = true
    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde
    @AppStorage(ServicioEmy.claveVoz) private var vozEmy: VozEmy = .cercana
    @AppStorage(ServicioPrecios.claveActivados) private var preciosAutomaticos = false
    @State private var confirmarOlvido = false
    @AppStorage("ultimaCopia") private var ultimaCopia: Double = 0
    // Solo para saber si hay alguna transacción.
    @Query(Consultas.unaCualquiera) private var movimientos: [MovimientoGuardado]

    var body: some View {
        List {
            if !movimientos.isEmpty && Date.now.timeIntervalSince1970 - ultimaCopia > 7 * 24 * 3600 {
                Section {
                    NavigationLink {
                        VistaCopiaDeSeguridad()
                    } label: {
                        EtiquetaDeFila(simbolo: "externaldrive.badge.exclamationmark") {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ultimaCopia == 0 ? "Aún no tienes copia de seguridad" : "Tu última copia tiene más de una semana")
                                Text(TextosDePrivacidad.avisoDeCopia)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section("Apariencia") {
                NavigationLink {
                    VistaColorAcento()
                } label: {
                    LabeledContent {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(acento.color)
                                .frame(width: 12, height: 12)
                            Text(acento.nombre)
                        }
                    } label: {
                        EtiquetaDeFila(simbolo: "paintpalette") { Text("Color de acento") }
                    }
                }
            }

            Section("Datos") {
                NavigationLink {
                    VistaCuentas()
                } label: {
                    EtiquetaDeFila(simbolo: "building.columns") { Text("Cuentas y tarjetas") }
                }
                NavigationLink {
                    VistaCategorias()
                } label: {
                    EtiquetaDeFila(simbolo: "square.grid.2x2") { Text("Categorías") }
                }
                NavigationLink {
                    VistaReglas()
                } label: {
                    EtiquetaDeFila(simbolo: "checklist") { Text("Reglas de categoría") }
                }
            }

            Section {
                // El selector va como valor de la fila, igual que «Color de acento»: con la
                // etiqueta dentro del selector, que ocupa todo el ancho, iOS bajaba el valor a
                // otra línea, descolocado.
                LabeledContent {
                    Picker("Cómo te responde", selection: $vozEmy) {
                        ForEach(VozEmy.allCases, id: \.self) { voz in
                            Text(voz.nombre).tag(voz)
                        }
                    }
                    .labelsHidden()
                } label: {
                    EtiquetaDeFila(simbolo: "text.bubble") { Text("Cómo te responde") }
                }
                Button(role: .destructive) {
                    confirmarOlvido = true
                } label: {
                    EtiquetaDeFila(simbolo: "trash", conAcento: false) { Text("Olvidar lo que recuerda Emy") }
                }
            } header: {
                Text("Emy")
            } footer: {
                Text("Emy guarda la conversación y lo que le enseñas («cuando digo el súper me refiero a Supermercado») solo en este iPhone.")
            }

            Section {
                NavigationLink {
                    VistaAppleIntelligence()
                } label: {
                    LabeledContent {
                        Text(EstadoDeIA.actual.nombre)
                    } label: {
                        EtiquetaDeFila(simbolo: "sparkles") { Text("Apple Intelligence") }
                    }
                }
            }

            Section {
                NavigationLink {
                    VistaAvisos()
                } label: {
                    EtiquetaDeFila(simbolo: "bell") { Text("Avisos") }
                }
            }

            Section("Captura automática") {
                NavigationLink {
                    VistaGuiaAtajo()
                } label: {
                    EtiquetaDeFila(simbolo: "wave.3.right.circle") { Text("Apple Pay automático") }
                }
            }

            Section {
                Toggle(isOn: $preciosAutomaticos) {
                    EtiquetaDeFila(simbolo: "chart.line.uptrend.xyaxis") { Text("Precios automáticos") }
                }
            } header: {
                Text("Inversiones")
            } footer: {
                Text(TextosDePrivacidad.preciosAutomaticos)
            }

            Section {
                Toggle(isOn: bloqueoConIdentificacion) {
                    EtiquetaDeFila(simbolo: "faceid") { Text("Bloquear con Face ID") }
                }
                NavigationLink {
                    VistaCopiaDeSeguridad()
                } label: {
                    EtiquetaDeFila(simbolo: "externaldrive") { Text("Copia de seguridad") }
                }
            } header: {
                Text("Seguridad")
            } footer: {
                Text("Con el bloqueo activado, los avisos no enseñan importes.")
            }

            Section {
                NavigationLink {
                    PantallaDiagnostico()
                } label: {
                    EtiquetaDeFila(simbolo: "stethoscope") { Text("Diagnóstico") }
                }
                LabeledContent("Versión", value: version)
            }
        }
        .listSectionSpacing(.compact)
        .navigationTitle("Ajustes")
        .tituloDePantalla()
        .onChange(of: bloqueoActivado) {
            // Los avisos de pagos ya programados cambian de texto con el bloqueo.
            Task { await AvisosDeControl.programarPagos(contexto: contexto) }
        }
        .onChange(of: preciosAutomaticos) { _, activados in
            if activados {
                Task { await ServicioPrecios.actualizar(contexto: contexto, forzar: true) }
            }
        }
        .confirmationDialog("¿Olvidar lo que recuerda Emy?", isPresented: $confirmarOlvido, titleVisibility: .visible) {
            Button("Olvidar conversación y lo aprendido", role: .destructive) {
                ServicioEmy.olvidarTodo(contexto: contexto)
            }
        } message: {
            Text("Se borran la conversación guardada y los nombres que le has enseñado. Tus cuentas no cambian.")
        }
    }

    private var version: String { Diagnostico.version }

    /// Encender el bloqueo es inmediato; apagarlo pide Face ID antes.
    private var bloqueoConIdentificacion: Binding<Bool> {
        Binding(
            get: { bloqueoActivado },
            set: { encender in
                if encender {
                    bloqueoActivado = true
                    Bloqueo.compartido.activar(true)
                } else {
                    Task {
                        if await Bloqueo.compartido.apagar() { bloqueoActivado = false }
                    }
                }
            })
    }
}
