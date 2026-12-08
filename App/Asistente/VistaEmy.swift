import EconoMyCore
import SwiftData
import SwiftUI

/// Emy, el asistente (PRD, ASI-1): preguntas con tus palabras, cifras calculadas por la app.
struct VistaEmy: View {
    /// Preguntas que se hacen solas al abrir (para las capturas).
    var preguntasIniciales: [String] = []

    @Environment(\.modelContext) private var contexto
    @State private var mensajes: [MensajeEmy] = []
    @State private var texto = ""
    @State private var estado: EstadoEmy = .esperando
    @State private var sugerencias: [String] = []
    /// El último mensaje de Emy hace su gesto un momento; los demás se quedan quietos.
    @State private var gesticulando: UUID?
    @FocusState private var escribiendo: Bool
    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde
    /// «Empezar de nuevo» borra la conversación: se pregunta antes.
    @State private var confirmandoEmpezar = false
    /// La respuesta que se está preparando: «Empezar de nuevo» la cancela para que no aparezca en la conversación nueva.
    @State private var respuestaEnCurso: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ScrollViewReader { desplazamiento in
                ScrollView {
                    if mensajes.isEmpty {
                        PortadaEmy(sugerencias: sugerencias, preguntar: preguntar)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            ForEach(mensajes) { mensaje in
                                BurbujaEmy(mensaje: mensaje, animada: gesticulando == mensaje.id, preguntar: preguntar)
                                    .id(mensaje.id)
                            }
                            if estado != .esperando {
                                EmyPreparando(estado: estado)
                                    .id("preparando")
                            }
                        }
                        .padding()
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: mensajes) {
                    if let ultimo = mensajes.last {
                        withAnimation { desplazamiento.scrollTo(ultimo.id, anchor: .top) }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { compositor }
            .navigationTitle("Emy")
            // El título, en la línea de los botones, como en las otras pestañas.
            .tituloDePantalla(principal: true)
            .toolbar {
                // La voz de Emy se elige en Ajustes → Emy, no aquí.
                if !mensajes.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Empezar de nuevo", systemImage: "square.and.pencil") {
                            confirmandoEmpezar = true
                        }
                    }
                }
            }
            .confirmationDialog(
                "¿Empezar de nuevo?", isPresented: $confirmandoEmpezar, titleVisibility: .visible
            ) {
                Button("Borrar la conversación", role: .destructive) {
                    respuestaEnCurso?.cancel()
                    respuestaEnCurso = nil
                    estado = .esperando
                    mensajes = []
                    ServicioEmy.borrarConversacion(contexto: contexto)
                }
            } message: {
                Text(Self.avisoAlEmpezar)
            }
            .navigationDestination(for: EnlaceRespuesta.self) { enlace in
                switch enlace {
                case let .movimientos(_, categoriaID, comercio, rango):
                    VistaPagosDeEmy(categoriaID: categoriaID, comercio: comercio, rango: rango)
                case let .transacciones(_, apartados):
                    VistaPagosDeEmy(apartados: apartados)
                case .presupuestos:
                    VistaPresupuestos()
                case .recurrentes:
                    VistaPagosRecurrentes()
                }
            }
        }
        .task {
            // El modelo se va cargando mientras se lee la pantalla y se escribe la pregunta.
            await IA.actual.precalentar()
        }
        .onChange(of: escribiendo) { _, activo in
            // Al tocar el campo, por si el sistema lo ha descargado desde que se abrió la pestaña.
            if activo { Task { await IA.actual.precalentar() } }
        }
        .task {
            sugerencias = Emy.sugerenciasIniciales(datos: ServicioEmy.datos(contexto: contexto), hoy: .now)
            if preguntasIniciales.isEmpty {
                mensajes = ServicioEmy.conversacion(contexto: contexto)
            }
            for pregunta in preguntasIniciales { await responder(pregunta) }
        }
    }

    /// Lo que se dice antes de borrar la conversación.
    static let avisoAlEmpezar = "Se borra esta conversación. Lo que le has enseñado a Emy se queda."

    /// El campo y el botón son dos piezas de cristal juntas: van en un mismo contenedor (DESIGN.md).
    private var compositor: some View {
        GlassEffectContainer(spacing: 8) {
            campoYBoton
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var campoYBoton: some View {
        HStack(spacing: 8) {
            TextField("Pregúntale a Emy", text: $texto, axis: .vertical)
                .lineLimit(1...4)
                .focused($escribiendo)
                .submitLabel(.send)
                .onSubmit { preguntar(texto) }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)
            Button {
                preguntar(texto)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.headline)
                    .foregroundStyle(ColorAcento.textoSobreRelleno)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glassProminent)
            .tint(acento.relleno)
            .buttonBorderShape(.circle)
            .disabled(texto.limpio.isEmpty || estado != .esperando)
            .accessibilityLabel("Enviar")
        }
    }

    /// Lo que VoiceOver dice al llegar una respuesta: quién habla y el texto, sin negritas.
    static func anuncio(de respuesta: RespuestaEmy) -> String {
        "Emy: " + respuesta.textoHablado
    }

    private func preguntar(_ pregunta: String) {
        let limpia = pregunta.limpio
        guard !limpia.isEmpty, estado == .esperando else { return }
        // «Esperando» se quita aquí, en el mismo paso que la comprobación: un segundo toque no cuela otra respuesta.
        estado = .pensando
        texto = ""
        respuestaEnCurso = Task { await responder(limpia) }
    }

    private func responder(_ pregunta: String) async {
        let enviada = MensajeEmy(pregunta: pregunta, respuesta: nil)
        mensajes.append(enviada)
        ServicioEmy.guardar(enviada, contexto: contexto)

        estado = .pensando
        let datos = ServicioEmy.datos(contexto: contexto)
        let anterior = mensajes.last { $0.respuesta != nil }?.respuesta?.consulta
        let consulta = await ServicioEmy.interpretar(
            pregunta, datos: datos, anterior: anterior, alias: ServicioEmy.alias(contexto: contexto), ia: IA.actual)
        // La conversación se reinició mientras se pensaba: esta respuesta ya no es de nadie.
        guard !Task.isCancelled else { return }

        // Un instante haciendo cuentas: se ve que la cifra la calcula la app.
        estado = .calculando
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        let respuesta = ServicioEmy.responder(consulta, datos: datos, ia: IA.actual)
        if respuesta.consulta.tipo == .aprender {
            ServicioEmy.aprender(respuesta.consulta, contexto: contexto)
        }
        estado = .esperando

        let mensaje = MensajeEmy(pregunta: nil, respuesta: respuesta)
        mensajes.append(mensaje)
        ServicioEmy.guardar(mensaje, contexto: contexto)
        // VoiceOver se ha quedado en el campo de texto: la respuesta se dice en voz alta.
        Anuncios.decir(Self.anuncio(de: respuesta))
        gesticulando = mensaje.id
        try? await Task.sleep(for: .seconds(2.5))
        if gesticulando == mensaje.id { gesticulando = nil }
    }
}

/// Emy pensando o haciendo cuentas, junto a un bocadillo que lo dice.
private struct EmyPreparando: View {
    let estado: EstadoEmy

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            EmyFigura(pose: estado == .pensando ? .piensa : .calcula, tamano: 36)
            Text(estado == .pensando ? "Pensando…" : "Haciendo cuentas…")
                .font(.subheadline)
                .italic()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(estado == .pensando ? "Emy está pensando" : "Emy está haciendo cuentas")
    }
}

/// Lo primero que se ve: Emy entera, quién es y preguntas de ejemplo.
private struct PortadaEmy: View {
    let sugerencias: [String]
    let preguntar: (String) -> Void

    var body: some View {
        VStack(spacing: 12) {
            EmyFigura(pose: .saluda, tamano: 112)
                .padding(.top, 8)
            Text("Hola, soy Emy")
                .font(.title2.bold())
            Text("Estoy aquí para ayudarte con tu dinero. Pregúntame como se lo preguntarías a alguien de confianza: cuánto gastaste en algo, cómo vas este mes o en qué se te va el dinero.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Label("Tus datos se quedan en tu iPhone. No envío nada a internet.", systemImage: "lock.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Sugerencias(lista: sugerencias, preguntar: preguntar)
                .padding(.top, 8)
        }
        .padding()
    }
}

private struct BurbujaEmy: View {
    let mensaje: MensajeEmy
    /// Solo la respuesta recién llegada hace su gesto.
    let animada: Bool
    let preguntar: (String) -> Void

    var body: some View {
        if let pregunta = mensaje.pregunta {
            HStack {
                Spacer(minLength: 48)
                Text(pregunta)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor.opacity(0.16), in: .rect(cornerRadius: 18))
                    // En la conversación, VoiceOver dice quién habla.
                    .accessibilityLabel("Tú: \(pregunta)")
            }
        } else if let respuesta = mensaje.respuesta {
            HStack(alignment: .bottom, spacing: 6) {
                EmyFigura(pose: respuesta.pose, tamano: 36, animada: animada)
                contenido(respuesta)
            }
        }
    }

    private func contenido(_ respuesta: RespuestaEmy) -> some View {
            VStack(alignment: .leading, spacing: 10) {
                Text(Negritas.conFormato(respuesta.texto))
                    // En la conversación, VoiceOver dice quién habla. Solo el texto lo dice: la
                    // burbuja lleva enlaces y botones, que no se pueden tapar con un solo elemento.
                    .accessibilityLabel("Emy: \(Negritas.plano(respuesta.texto))")
                if !respuesta.lineas.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(respuesta.lineas, id: \.self) { linea in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•").foregroundStyle(.secondary)
                                // Una línea larga pasa a la siguiente en vez de cortarse con «…».
                                Text(Negritas.conFormato(linea))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                if let puntos = respuesta.puntos, !puntos.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(puntos.enumerated()), id: \.offset) { _, punto in
                            PuntoDeEmy(punto: punto)
                        }
                    }
                }
                ForEach(respuesta.barras, id: \.titulo) { barra in
                    VStack(alignment: .leading, spacing: 4) {
                        FilaAdaptable {
                            Text(barra.titulo)
                        } cifra: {
                            Text(barra.valor).monospacedDigit()
                        }
                        .font(.subheadline)
                        BarraPresupuesto(fraccion: barra.fraccion)
                    }
                    .accessibilityElement(children: .combine)
                }
                ForEach(respuesta.filas, id: \.titulo) { fila in
                    FilaAdaptable {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fila.titulo)
                            Text(Formato.proximoDia(fila.fecha))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } cifra: {
                        Text(Formato.dinero(fila.importe)).monospacedDigit()
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
                if let enlace = respuesta.enlace {
                    NavigationLink(value: enlace) {
                        Text(enlace.titulo).fontWeight(.semibold)
                    }
                }
                if let fuente = respuesta.fuente {
                    Text(fuente)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Sugerencias(lista: respuesta.sugerencias, preguntar: preguntar)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 18))
    }
}

/// Un consejo: una bombilla (o una marca si va bien), el texto y su enlace a las transacciones.
private struct PuntoDeEmy: View {
    let punto: PuntoRespuesta

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: punto.positivo ? "checkmark.circle" : "lightbulb")
                .foregroundStyle(.tint)
                .accessibilityLabel(punto.positivo ? "Va bien" : "Consejo")
            VStack(alignment: .leading, spacing: 6) {
                Text(Negritas.conFormato(punto.texto))
                    .fixedSize(horizontal: false, vertical: true)
                if let enlace = punto.enlace {
                    NavigationLink(value: enlace) {
                        Text(enlace.titulo)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                    }
                }
            }
        }
    }
}

/// Preguntas que se pueden tocar para seguir la conversación.
private struct Sugerencias: View {
    let lista: [String]
    let preguntar: (String) -> Void

    var body: some View {
        if !lista.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(lista, id: \.self) { sugerencia in
                    Button { preguntar(sugerencia) } label: {
                        // Con letra grande la pregunta ocupa las líneas que necesite, sin cortarse.
                        Text(sugerencia)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(Color.primary)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension EnlaceRespuesta {
    var titulo: String {
        switch self {
        case let .movimientos(titulo, _, _, _), let .presupuestos(titulo), let .recurrentes(titulo),
             let .transacciones(titulo, _): titulo
        }
    }
}
