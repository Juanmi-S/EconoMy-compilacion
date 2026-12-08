import Foundation
import Synchronization
import UserNotifications

/// Un aviso de la app, antes de dárselo a iOS. Todos los avisos pasan por aquí: no hay otra
/// forma de crear una notificación, así que ninguna puede salir sin la categoría que la
/// oculta en la pantalla bloqueada (PRD, SEG-4).
struct Aviso: Equatable, Sendable {
    let id: String
    var titulo = ""
    let cuerpo: String
    /// Los segundos que faltan para que salte; `nil` si sale ahora.
    var espera: TimeInterval? = nil
    var conSonido = true
    /// Se repite cada semana, el mismo día y a la misma hora, a partir de `espera`.
    var repetirCadaSemana = false
}

enum PermisoDeAvisos: Equatable, Sendable {
    /// iOS aún no le ha preguntado al usuario.
    case sinDecidir
    case concedido
    case denegado
}

/// Lo que la app necesita de las notificaciones de iOS. Las pruebas ponen uno de mentira.
protocol CentroDeAvisos: Sendable {
    func permiso() async -> PermisoDeAvisos
    /// Enseña la pregunta de iOS. Devuelve `true` si el usuario deja avisar.
    func pedirPermiso() async -> Bool
    func programar(_ aviso: Aviso) async throws
    /// Los identificadores de los avisos programados que aún no han saltado.
    func pendientes() async -> [String]
    func cancelar(_ ids: [String])
}

extension CentroDeAvisos {
    /// `true` si se puede avisar. Si iOS aún no ha preguntado, se pregunta ahora, que es
    /// cuando la app tiene su primer aviso que dar; con `preguntando` a `false` (un Atajo,
    /// sin pantalla) no se pregunta y se espera a que la app se abra.
    func puedeAvisar(preguntando: Bool = true) async -> Bool {
        switch await permiso() {
        case .concedido:
            return true
        case .denegado:
            return false
        case .sinDecidir:
            guard preguntando else { return false }
            return await pedirPermiso()
        }
    }
}

/// Las notificaciones de iOS.
struct CentroDelSistema: CentroDeAvisos {
    func permiso() async -> PermisoDeAvisos {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .sinDecidir
        case .denied: .denegado
        default: .concedido
        }
    }

    func pedirPermiso() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func programar(_ aviso: Aviso) async throws {
        try await UNUserNotificationCenter.current().add(Self.peticion(aviso))
    }

    func pendientes() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
    }

    func cancelar(_ ids: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Lo que se le da a iOS. La categoría va siempre.
    static func peticion(_ aviso: Aviso, ahora: Date = .now) -> UNNotificationRequest {
        let contenido = UNMutableNotificationContent()
        contenido.title = aviso.titulo
        contenido.body = aviso.cuerpo
        contenido.categoryIdentifier = Avisos.categoria
        if aviso.conSonido { contenido.sound = .default }
        // Sin disparador, el aviso se muestra en cuanto se añade.
        let disparador: UNNotificationTrigger? = aviso.espera.map { (espera: TimeInterval) -> UNNotificationTrigger in
            guard aviso.repetirCadaSemana else {
                return UNTimeIntervalNotificationTrigger(timeInterval: max(1, espera), repeats: false)
            }
            // Un disparador por intervalo repetiría desde el momento de programarlo; con el día de
            // la semana y la hora de la primera vez, salta justo a esa hora cada semana.
            let primera = ahora.addingTimeInterval(max(1, espera))
            let componentes = Calendar.current.dateComponents([.weekday, .hour, .minute], from: primera)
            return UNCalendarNotificationTrigger(dateMatching: componentes, repeats: true)
        }
        return UNNotificationRequest(identifier: aviso.id, content: contenido, trigger: disparador)
    }
}

/// En las capturas y las pruebas de interfaz no se avisa de nada ni se pregunta nada: la
/// pregunta de iOS taparía la app.
struct CentroMudo: CentroDeAvisos {
    func permiso() async -> PermisoDeAvisos { .concedido }
    func pedirPermiso() async -> Bool { true }
    func programar(_ aviso: Aviso) async throws {}
    func pendientes() async -> [String] { [] }
    func cancelar(_ ids: [String]) {}
}

/// Con la app abierta, iOS no enseña las notificaciones de la propia app si nadie se lo pide:
/// el aviso de un presupuesto, que salta justo al apuntar un gasto, no se veía nunca.
final class DelegadoDeAvisos: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let compartido = DelegadoDeAvisos()

    /// Cómo se enseña un aviso que llega con la app abierta: igual que con la app cerrada.
    static let conLaAppAbierta: UNNotificationPresentationOptions = [.banner, .list, .sound]

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler(PresentacionDeAvisos.opcionesAhora())
    }
}

/// Qué se enseña de un aviso que llega con la app abierta. Con la app bloqueada o tapada
/// (Face ID sin pasar, velo del selector de apps) el aviso solo va al Centro de notificaciones:
/// sin banner ni sonido, que SpringBoard pintaría con los importes encima del bloqueo. Es la
/// segunda capa: la primera es la categoría con el iPhone bloqueado y la tercera, que con el
/// bloqueo activado los avisos no llevan importes (`Avisos.conImportes`).
enum PresentacionDeAvisos {
    /// Lo que enseña iOS cuando la app tapa su contenido: solo el Centro de notificaciones.
    static let conLaAppTapada: UNNotificationPresentationOptions = [.list]

    /// Hasta que el bloqueo diga otra cosa, la app cuenta como tapada.
    private static let tapada = Mutex(true)

    /// Lo llama el bloqueo cada vez que cambia lo que tapa.
    static func appTapada(_ tapada: Bool) {
        Self.tapada.withLock { $0 = tapada }
    }

    static func opciones(appTapada: Bool) -> UNNotificationPresentationOptions {
        appTapada ? conLaAppTapada : DelegadoDeAvisos.conLaAppAbierta
    }

    static func opcionesAhora() -> UNNotificationPresentationOptions {
        opciones(appTapada: tapada.withLock { $0 })
    }
}

enum Avisos {
    /// Los importes de los avisos se protegen en tres capas: con el iPhone bloqueado y las
    /// vistas previas ocultas, solo se lee el texto de `categoriaDelSistema`; con la app
    /// delante y tapada, `PresentacionDeAvisos` no enseña banner; y con el bloqueo de la app
    /// activado, los avisos ni siquiera llevan importes (`conImportes`).
    static let categoria = "aviso-economy"

    static let claveBloqueo = "bloqueoActivado"

    /// El ajuste del bloqueo con Face ID; de serie, activado. Es la única lectura de esa clave
    /// fuera de las pantallas: el bloqueo y los avisos la comparten.
    static func bloqueoActivado(_ ajustes: UserDefaults = .standard) -> Bool {
        ajustes.object(forKey: claveBloqueo) as? Bool ?? true
    }

    /// `true` si los avisos pueden llevar importes de dinero: solo con el bloqueo apagado.
    static func conImportes(_ ajustes: UserDefaults = .standard) -> Bool {
        !bloqueoActivado(ajustes)
    }

    static var categoriaDelSistema: UNNotificationCategory {
        UNNotificationCategory(
            identifier: categoria, actions: [], intentIdentifiers: [],
            hiddenPreviewsBodyPlaceholder: "Aviso de EconoMy", options: [])
    }

    /// El centro de la app: el de iOS, o uno mudo si la app trabaja en memoria.
    static var centro: any CentroDeAvisos {
        ModoArranque.actual.enMemoria ? CentroMudo() : CentroDelSistema()
    }

    /// Al arrancar: la categoría que oculta los avisos y quien los enseña con la app abierta.
    static func preparar() {
        let centro = UNUserNotificationCenter.current()
        centro.setNotificationCategories([categoriaDelSistema])
        centro.delegate = DelegadoDeAvisos.compartido
    }

    /// Lo que se dice cuando el usuario activa un aviso y iOS no deja avisar.
    static let sinPermiso =
        "EconoMy no tiene permiso para enviarte notificaciones. Actívalas en Ajustes del iPhone → Notificaciones → EconoMy."
}
