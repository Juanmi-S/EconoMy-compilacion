import EconoMyCore
import SwiftData
import SwiftUI

struct VistaPrincipal: View {
    @Environment(\.modelContext) private var contexto
    @Environment(\.scenePhase) private var fase
    @State private var pestana: Pestana
    @State private var importacion: Importacion?
    /// El ticket que ha llegado con «Abrir en EconoMy», ya leído, hasta que se pueda enseñar.
    @State private var llegado: FuenteTicket?
    @State private var bloqueo = Bloqueo.compartido
    /// La tarjeta con la que se ha pagado y que no es de ninguna cuenta: se pide asociarla.
    @State private var tarjetaSinAsociar: TarjetaSinAsociar?
    /// Las que se han dejado para luego («Ahora no»): no se vuelve a preguntar hasta que la
    /// app se abra otra vez.
    @State private var tarjetasAplazadas: Set<String> = []
    @State private var ultimaTarjetaPreguntada: String?

    init(pestana: Pestana = .inicio) {
        _pestana = State(initialValue: pestana)
    }

    var body: some View {
        tabs
            // «Abrir en EconoMy» desde Correo (tickets de Mercadona) o la app de Carrefour.
            // Con la app bloqueada, la importación espera a que te identifiques.
            // El archivo se lee enseguida (fuera del hilo de la pantalla y con tope de tamaño) y
            // la copia que iOS dejó dentro de la app se borra: el ticket queda solo en memoria.
            .onOpenURL { url in
                guard url.isFileURL else { return }
                Task {
                    do {
                        llegado = try await BuzonDeEntrada.recibir(url)
                        bloqueo.recibir(url)
                    } catch {
                        ErroresDeGuardado.compartido.avisar(
                            titulo: "No se ha podido abrir el archivo",
                            mensaje: (error as? ErrorTicket)?.errorDescription ?? "No se ha podido leer el archivo.")
                    }
                }
            }
            .onChange(of: bloqueo.urlPorAbrir, initial: true) { _, url in
                guard url != nil else { return }
                bloqueo.urlPorAbrir = nil
                if let fuente = llegado {
                    importacion = Importacion(fuente: fuente)
                    llegado = nil
                }
            }
            .sheet(item: $importacion) { importacion in
                VistaImportarTicket(fuente: importacion.fuente)
            }
            .sheet(item: $tarjetaSinAsociar, onDismiss: trasLaTarjeta) { tarjeta in
                HojaTarjetaSinAsociar(tarjeta: tarjeta)
            }
            .task { preguntarPorTarjetas() }
            .onChange(of: fase) { _, nueva in
                switch nueva {
                case .active: preguntarPorTarjetas()
                case .background: tarjetasAplazadas = []
                default: break
                }
            }
    }

    /// Al abrirse: si se ha pagado con una tarjeta que no es de ninguna cuenta, se pregunta
    /// de cuál es. De una en una, y sin tapar un ticket que se esté importando.
    private func preguntarPorTarjetas() {
        guard tarjetaSinAsociar == nil, importacion == nil else { return }
        let pendiente = TarjetasPendientes.revisar(en: contexto).first { !tarjetasAplazadas.contains($0.id) }
        ultimaTarjetaPreguntada = pendiente?.id
        tarjetaSinAsociar = pendiente
    }

    /// Al cerrarse la hoja: esa tarjeta ya no se pregunta en esta visita (asociada, descartada
    /// o dejada para luego), y se pasa a la siguiente si la hay.
    private func trasLaTarjeta() {
        if let preguntada = ultimaTarjetaPreguntada { tarjetasAplazadas.insert(preguntada) }
        preguntarPorTarjetas()
    }

    private var tabs: some View {
        TabView(selection: $pestana) {
            Tab("Inicio", systemImage: "house.fill", value: Pestana.inicio) {
                VistaInicio()
            }
            Tab("Transacciones", systemImage: "list.bullet.rectangle.portrait", value: Pestana.movimientos) {
                VistaMovimientos()
            }
            Tab("Estadísticas", systemImage: "chart.bar.xaxis", value: Pestana.informes) {
                VistaInformes()
            }
            // Con el papel de búsqueda, iOS 26 lo pone como botón redondo junto a la barra.
            Tab("Emy", systemImage: "sparkles", value: Pestana.emy, role: .search) {
                VistaEmy()
            }
        }
    }
}
