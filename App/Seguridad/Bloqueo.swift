import EconoMyCore
import Observation
import SwiftUI
import UIKit

/// El bloqueo de la app (PRD, SEG-1): Face ID al abrirla y al volver tras un minuto en segundo
/// plano, y el contenido oculto en cuanto deja de estar activa.
///
/// El bloqueo y el velo se pintan en una ventana propia, por encima de todo: de las pestañas y
/// también de las hojas, que una capa dentro de la pantalla no llega a tapar. Mientras esa
/// ventana está puesta, lo de debajo no se puede tocar ni leer con VoiceOver.
@MainActor
@Observable
final class Bloqueo {
    /// El de la app. Se crea al aparecer la primera pantalla, con los ajustes ya leídos.
    static let compartido = Bloqueo(
        activado: activadoEnAjustes, margen: margenDeLaApp, autenticador: Autenticacion.actual)

    /// La regla: cuándo está bloqueada y qué archivo espera (núcleo).
    private(set) var estado: EstadoDeBloqueo
    /// La app no está activa: selector de apps, Face ID en curso, Centro de control.
    private(set) var velada = false
    /// Un archivo de «Abrir en EconoMy» que ya se puede abrir. Quien lo abre lo pone a `nil`.
    var urlPorAbrir: URL?
    /// `true` si la ventana del bloqueo ya está puesta sobre la app.
    private(set) var conVentana = false

    @ObservationIgnored private var autenticando = false
    /// Ya hubo una ventana y se soltó (la escena se desconectó): la siguiente es una reconexión.
    @ObservationIgnored private var reconectando = false
    @ObservationIgnored private var ventana: UIWindow?
    @ObservationIgnored private var avisos: [any NSObjectProtocol] = []
    @ObservationIgnored private let autenticador: any Autenticador
    @ObservationIgnored private let reloj: @MainActor () -> ContinuousClock.Instant

    init(
        activado: Bool, margen: Duration = EstadoDeBloqueo.margenDeSerie, autenticador: any Autenticador,
        reloj: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        estado = EstadoDeBloqueo(activado: activado, margen: margen)
        self.autenticador = autenticador
        self.reloj = reloj
    }

    /// Lo que tapa la ventana ahora mismo.
    var tapa: Bool { estado.bloqueada || velada }

    // MARK: Ajustes

    /// El bloqueo cuenta cuando la configuración inicial está hecha y el ajuste, encendido
    /// (lo está de serie).
    static var activadoEnAjustes: Bool {
        let ajustes = UserDefaults.standard
        return ajustes.bool(forKey: "configuracionCompletada") && Avisos.bloqueoActivado(ajustes)
    }

    /// Un minuto. Solo las pruebas de interfaz, en una compilación de depuración, lo acortan.
    private static var margenDeLaApp: Duration {
        #if DEBUG
        let segundos = UserDefaults.standard.integer(forKey: "margenDeBloqueoDePrueba")
        if ModoArranque.actual == .pruebas, segundos > 0 { return .seconds(segundos) }
        #endif
        return EstadoDeBloqueo.margenDeSerie
    }

    /// Enciende el bloqueo, o lo deja como digan los ajustes al terminar la configuración
    /// inicial. No bloquea en el momento.
    func activar(_ activado: Bool) {
        estado.activar(activado)
        actualizarVentana()
    }

    /// Apagar el bloqueo pide identificarse: si no, cualquiera con el iPhone desbloqueado en
    /// la mano lo quitaría. Devuelve si se ha apagado.
    func apagar() async -> Bool {
        guard await autenticador.autenticar(motivo: "Confirma que eres tú para quitar el bloqueo") else { return false }
        estado.activar(false)
        actualizarVentana()
        return true
    }

    // MARK: Vida de la app

    /// Al aparecer la primera pantalla: si la app arranca bloqueada, pide Face ID.
    func arrancar() {
        if estado.bloqueada { pedirIdentificacion() }
        actualizarVentana()
    }

    /// La app deja de estar activa: se tapa ya, antes de que iOS le haga la foto del selector.
    func seDesactiva() {
        velada = true
        actualizarVentana()
    }

    func pasaAlFondo() {
        velada = true
        estado.saleAlFondo(en: reloj())
        actualizarVentana()
    }

    /// La app vuelve del segundo plano y aún no se ve: si ha pasado el minuto, se bloquea ya.
    func vuelveDelFondo() {
        estado.comprobar(en: reloj())
        actualizarVentana()
    }

    /// La app vuelve a estar activa. Si viene del segundo plano y está bloqueada, pide Face ID;
    /// si solo se había desactivado (por ejemplo, por el propio Face ID), no insiste.
    func seActiva() {
        let veniaDelFondo = estado.salida != nil
        velada = false
        if estado.vuelve(en: reloj()), veniaDelFondo {
            pedirIdentificacion()
        }
        actualizarVentana()
    }

    // MARK: Identificarse

    func pedirIdentificacion() {
        guard estado.bloqueada, !autenticando else { return }
        autenticando = true
        Task {
            let identificado = await autenticador.autenticar(motivo: "Desbloquea EconoMy para ver tus finanzas")
            autenticando = false
            if identificado { desbloquear() }
        }
    }

    private func desbloquear() {
        if let pendiente = estado.desbloquear() {
            urlPorAbrir = pendiente
        }
        actualizarVentana()
    }

    // MARK: «Abrir en EconoMy»

    /// Llega un archivo. Si la app está bloqueada (o le toca bloquearse), espera al desbloqueo.
    func recibir(_ url: URL) {
        if let abrir = estado.recibir(url, en: reloj()) {
            urlPorAbrir = abrir
        }
        actualizarVentana()
    }

    // MARK: Ventana

    /// Pone la ventana del bloqueo sobre la app y empieza a seguir la vida de la escena. Si la
    /// ventana actual es de otra escena (iOS desconectó la anterior y creó una nueva sin
    /// matar el proceso), la suelta y pone una nueva, y lo trata como volver del segundo plano.
    func conectar(a escena: UIWindowScene?) {
        guard let escena else { return }
        if let ventana {
            guard ventana.windowScene !== escena else { return }
            soltarVentana()
        }
        let ventana = UIWindow(windowScene: escena)
        ventana.windowLevel = .alert + 1
        // Opaca desde el primer instante, aunque su contenido aún no se haya pintado.
        ventana.backgroundColor = .systemBackground
        let contenido = UIHostingController(rootView: VistaDeCierre(bloqueo: self))
        contenido.view.backgroundColor = .systemBackground
        ventana.rootViewController = contenido
        ventana.accessibilityViewIsModal = true
        self.ventana = ventana
        conVentana = true

        avisos = [
            seguir(UIScene.willDeactivateNotification, en: escena) { $0.seDesactiva() },
            seguir(UIScene.didEnterBackgroundNotification, en: escena) { $0.pasaAlFondo() },
            seguir(UIScene.willEnterForegroundNotification, en: escena) { $0.vuelveDelFondo() },
            seguir(UIScene.didActivateNotification, en: escena) { $0.seActiva() },
            seguir(UIScene.didDisconnectNotification, en: escena) { $0.escenaDesconectada() },
        ]
        if escena.activationState != .foregroundActive {
            velada = true
        } else if reconectando {
            // La escena nueva ya está delante y no avisará de que se activa: se trata ya.
            seActiva()
            pedirIdentificacion()
        }
        reconectando = false
        actualizarVentana()
    }

    /// iOS ha desconectado la escena sin terminar la app: se suelta su ventana y se tapa todo,
    /// contando desde ahora como tiempo fuera. La escena nueva, al conectarse, vuelve a poner
    /// la ventana y exige Face ID si ha pasado el margen.
    func escenaDesconectada() {
        soltarVentana()
        velada = true
        estado.saleAlFondo(en: reloj())
    }

    private func soltarVentana() {
        for aviso in avisos { NotificationCenter.default.removeObserver(aviso) }
        avisos = []
        ventana?.isHidden = true
        ventana?.rootViewController = nil
        ventana = nil
        conVentana = false
        reconectando = true
    }

    /// Los avisos de la escena llegan en el momento, antes que los de SwiftUI: así el velo está
    /// puesto cuando iOS hace la foto para el selector de apps.
    private func seguir(
        _ nombre: Notification.Name, en escena: UIWindowScene, _ accion: @escaping @MainActor (Bloqueo) -> Void
    ) -> any NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: nombre, object: escena, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { accion(self) }
            }
        }
    }

    /// Enseña u oculta la ventana y, mientras tapa, deja lo de debajo fuera del alcance de
    /// VoiceOver y sin teclado.
    private func actualizarVentana() {
        let tapar = tapa
        // Los avisos con cifras no salen como banner mientras la app tapa su contenido.
        if self === Bloqueo.compartido { PresentacionDeAvisos.appTapada(tapar) }
        guard let ventana else { return }
        if ventana.isHidden == tapar {
            ventana.isHidden = !tapar
        }
        for otra in ventana.windowScene?.windows ?? [] where otra !== ventana {
            otra.accessibilityElementsHidden = tapar
            if estado.bloqueada { otra.endEditing(true) }
        }
    }
}

/// Lo que se ve en la ventana del bloqueo: el bloqueo si la app está bloqueada y, si no, el velo.
struct VistaDeCierre: View {
    let bloqueo: Bloqueo

    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde

    var body: some View {
        ZStack {
            if bloqueo.estado.bloqueada {
                VistaBloqueo(desbloquear: { bloqueo.pedirIdentificacion() })
            } else {
                VistaVelo()
            }
        }
        .tint(acento.color)
        .environment(\.locale, Formato.es)
    }
}
