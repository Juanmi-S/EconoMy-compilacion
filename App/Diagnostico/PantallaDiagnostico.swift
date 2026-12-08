import EconoMyCore
import FoundationModels
import SwiftUI
import UIKit

/// Diagnóstico (Ajustes → Diagnóstico), como lo define el TRD: la versión, el estado de la IA,
/// los últimos errores, los tiempos medidos, la evaluación de la IA y un botón para exportar
/// el registro. Sin un Mac, es la única forma de saber qué pasa en el iPhone.
struct PantallaDiagnostico: View {
    @State private var registro = Diagnostico.compartido.registro
    @State private var exportable: URL?
    @State private var confirmandoVaciar = false
    @State private var evaluando = false
    @State private var evaluados = 0
    @State private var evaluacion: EvaluacionDeIA.Resultado?
    @State private var tareaDeEvaluacion: Task<Void, Never>?

    @State private var comercio = "MERCADONA VALENCIA"
    @State private var categoria: String?
    @State private var mensajeError: String?
    @State private var pensando = false
    @State private var medidas: [MedidorDeRendimiento.Medida] = []
    @State private var midiendo = false

    private let modelo = SystemLanguageModel.default
    private static let ejemplosDeImporte = ["12,50 €", "1234,56 €", "-3,20 €"]

    var body: some View {
        Form {
            Section("Versión") {
                LabeledContent("EconoMy", value: Diagnostico.version)
                LabeledContent("Sistema", value: Diagnostico.sistema)
            }

            Section {
                ForEach(RegistroDeDiagnostico.operacionesMedidas, id: \.self) { operacion in
                    filaDeTiempos(operacion)
                }
            } header: {
                Text("Tiempos medidos")
            } footer: {
                Text(Self.explicacionDeTiempos)
            }

            Section("Últimos errores") {
                let errores = Array(registro.errores.prefix(Self.erroresALaVista))
                if errores.isEmpty {
                    Text("Ningún error registrado.")
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(errores.enumerated()), id: \.offset) { _, entrada in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entrada.operacion.nombre)
                        Text(Diagnostico.descripcion(de: entrada))
                            .font(.footnote.monospaced())
                            .textSelection(.enabled)
                        Text(entrada.fecha, format: .dateTime.day().month().hour().minute().second())
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Apple Intelligence") {
                LabeledContent("Estado", value: estadoDelModelo)
            }

            seccionDeEvaluacion

            Section {
                if let exportable {
                    ShareLink(item: exportable) {
                        Label("Exportar el registro", systemImage: "square.and.arrow.up")
                    }
                }
                Button("Vaciar el registro", role: .destructive) { confirmandoVaciar = true }
                    .disabled(registro.entradas.isEmpty)
            } header: {
                Text("Registro")
            } footer: {
                Text(Self.explicacionDelRegistro)
            }

            if modelo.isAvailable {
                Section {
                    TextField("Comercio", text: $comercio)
                    Button(pensando ? "Pensando…" : "Categorizar con Apple Intelligence") {
                        Task { await categorizar() }
                    }
                    .disabled(pensando || comercio.isEmpty)
                    if let categoria {
                        LabeledContent("Categoría", value: categoria)
                    }
                    if let mensajeError {
                        Text(mensajeError).foregroundStyle(.red)
                    }
                } header: {
                    Text("Prueba de categorización")
                } footer: {
                    Text("El modelo funciona dentro del iPhone: el comercio no sale del teléfono.")
                }
            }

            Section("Núcleo") {
                ForEach(Self.ejemplosDeImporte, id: \.self) { texto in
                    LabeledContent(texto, value: importeLeido(texto))
                }
            }

            Section {
                Button("Medir con 10.000 transacciones") { medir(10_000) }
                Button("Medir con 20.000 transacciones") { medir(20_000) }
                if midiendo {
                    ProgressView("Midiendo…")
                }
                ForEach(medidas) { medida in
                    LabeledContent {
                        Text(segundos(medida.segundos))
                    } label: {
                        Text(medida.nombre)
                        if let objetivo = medida.textoDelObjetivo {
                            Text(objetivo)
                        }
                    }
                }
            } header: {
                Text("Rendimiento")
            } footer: {
                Text("Usa transacciones inventadas en una base de datos aparte, que se borra al terminar. No toca tus datos. Mientras mide, la app no responde.")
            }
            .disabled(midiendo)
        }
        .navigationTitle("Diagnóstico")
        .tituloDePantalla()
        .onAppear { recargar() }
        .onDisappear {
            tareaDeEvaluacion?.cancel()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .confirmationDialog("¿Vaciar el registro?", isPresented: $confirmandoVaciar, titleVisibility: .visible) {
            Button("Vaciar", role: .destructive) {
                Diagnostico.compartido.vaciar()
                recargar()
            }
        } message: {
            Text("Se borran los errores y los tiempos medidos. Tus datos no se tocan.")
        }
    }

    // MARK: Registro

    static let erroresALaVista = 20
    static let explicacionDeTiempos = "El arranque va desde que iOS lanza la app hasta su primera pantalla. "
        + "El Atajo se mide de principio a fin en cada pago, y la sugerencia, cada vez que Apple Intelligence propone una categoría."
    static let explicacionDelRegistro = "El registro guarda qué operación fue, cuánto tardó y el código del error. "
        + "No lleva importes, comercios ni ningún otro dato tuyo."

    private func recargar() {
        registro = Diagnostico.compartido.registro
        exportable = Diagnostico.compartido.exportar()
    }

    private func filaDeTiempos(_ operacion: OperacionDiagnosticada) -> some View {
        let tiempos = registro.tiempos(de: operacion)
        return LabeledContent {
            Text(tiempos.map { RegistroDeDiagnostico.segundos($0.ultimo) } ?? "Sin medir")
        } label: {
            Text(operacion.nombre)
            Text(Self.detalle(de: tiempos, objetivo: operacion.objetivoEnSegundos))
        }
    }

    /// «Dentro del objetivo (menos de 1 s). Mediana 0,79 s, máximo 1,10 s, 12 medidas.»
    static func detalle(de tiempos: ResumenDeTiempos?, objetivo: Double?) -> String {
        let meta = objetivo.map { "menos de \($0.formatted(.number.locale(Formato.es))) s" }
        guard let tiempos else { return meta.map { "Objetivo: \($0)." } ?? "" }
        var partes: [String] = []
        if let objetivo, let meta {
            partes.append(tiempos.ultimo < objetivo ? "Dentro del objetivo (\(meta))." : "Por encima del objetivo (\(meta)).")
        }
        let medidas = tiempos.medidas == 1 ? "1 medida" : "\(tiempos.medidas) medidas"
        partes.append(
            "Mediana \(RegistroDeDiagnostico.segundos(tiempos.mediana)), "
                + "máximo \(RegistroDeDiagnostico.segundos(tiempos.maximo)), \(medidas).")
        return partes.joined(separator: " ")
    }

    // MARK: Evaluación de la IA

    @ViewBuilder private var seccionDeEvaluacion: some View {
        Section {
            if IA.actual.disponible {
                Button(evaluando ? "Parar la evaluación" : "Evaluar con 100 comercios inventados") {
                    if evaluando {
                        tareaDeEvaluacion?.cancel()
                    } else {
                        evaluar()
                    }
                }
            } else {
                Text("Hace falta Apple Intelligence para evaluarla.")
                    .foregroundStyle(.secondary)
            }
            if evaluando {
                ProgressView(value: Double(evaluados), total: Double(EvaluacionDeIA.casos.count)) {
                    Text("\(evaluados) de \(EvaluacionDeIA.casos.count)")
                }
            }
            if let evaluacion {
                LabeledContent {
                    Text("\(evaluacion.aciertos) de \(evaluacion.total) (\(evaluacion.porcentaje) %)")
                } label: {
                    Text("Aciertos")
                    Text(Self.veredicto(evaluacion.cumpleElAcierto, objetivo: "al menos un \(EvaluacionDeIA.objetivoDeAcierto) %"))
                }
                LabeledContent {
                    Text(RegistroDeDiagnostico.segundos(evaluacion.segundosDeMedia))
                } label: {
                    Text("Tiempo medio")
                    Text(Self.veredicto(evaluacion.cumpleElTiempo, objetivo: "menos de 2 s"))
                }
                LabeledContent("La más lenta", value: RegistroDeDiagnostico.segundos(evaluacion.segundosMaximos))
                if evaluacion.sinRespuesta > 0 {
                    LabeledContent("Sin respuesta", value: "\(evaluacion.sinRespuesta)")
                }
                if !evaluacion.fallos.isEmpty {
                    DisclosureGroup("Fallos (\(evaluacion.fallos.count))") {
                        ForEach(evaluacion.fallos, id: \.caso) { fallo in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(fallo.caso.comercio)
                                Text("Esperaba \(fallo.caso.esperada) y dijo \(fallo.sugerida ?? "nada")")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        } header: {
            Text("Evaluación de Apple Intelligence")
        } footer: {
            Text(Self.explicacionDeLaEvaluacion)
        }
    }

    static let explicacionDeLaEvaluacion = "Los comercios son inventados: no usa tus datos. Tarda unos minutos; "
        + "deja esta pantalla abierta."

    static func veredicto(_ cumple: Bool, objetivo: String) -> String {
        cumple ? "Cumple el objetivo: \(objetivo)." : "No llega al objetivo: \(objetivo)."
    }

    private func evaluar() {
        evaluando = true
        evaluados = 0
        evaluacion = nil
        // Son unos minutos: mientras dura, la pantalla no se apaga sola.
        UIApplication.shared.isIdleTimerDisabled = true
        tareaDeEvaluacion = Task {
            let resultado = await EvaluadorDeIA.evaluar(ia: IA.actual) { evaluados = $0 }
            evaluacion = resultado.total > 0 ? resultado : nil
            evaluando = false
            UIApplication.shared.isIdleTimerDisabled = false
            recargar()
        }
    }

    // MARK: Pruebas sueltas

    private var estadoDelModelo: String {
        switch modelo.availability {
        case .available:
            "Disponible ✅"
        case .unavailable(.deviceNotEligible):
            "Este dispositivo no es compatible"
        case .unavailable(.appleIntelligenceNotEnabled):
            "Desactivada: actívala en Ajustes → Apple Intelligence y Siri"
        case .unavailable(.modelNotReady):
            "El modelo todavía se está descargando"
        case .unavailable:
            "No disponible"
        @unknown default:
            "Estado desconocido"
        }
    }

    private func importeLeido(_ texto: String) -> String {
        guard let valor = LectorDeImportes.decimal(desde: texto) else { return "—" }
        return Formato.dinero(valor)
    }

    private func medir(_ cantidad: Int) {
        midiendo = true
        medidas = []
        Task {
            medidas = await MedidorDeRendimiento.medir(cantidad: cantidad).medidas
            midiendo = false
        }
    }

    private func segundos(_ valor: Double) -> String {
        valor.formatted(.number.precision(.fractionLength(2)).locale(Formato.es)) + " s"
    }

    private func categorizar() async {
        pensando = true
        mensajeError = nil
        defer { pensando = false }

        do {
            let sesion = LanguageModelSession(instructions: """
                Eres el categorizador de una app de finanzas personales en España. \
                Recibes el nombre de un comercio tal como aparece en un pago con tarjeta \
                y eliges la categoría de gasto que mejor encaja.
                """)
            let respuesta = try await sesion.respond(
                to: "Comercio: \(comercio)",
                generating: CategoriaSugerida.self
            )
            categoria = respuesta.content.categoria
        } catch {
            mensajeError = "No se ha podido categorizar: \(error.localizedDescription)"
        }
    }
}
