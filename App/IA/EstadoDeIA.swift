import Foundation
import FoundationModels

/// Si este iPhone puede usar Apple Intelligence y, si no, por qué. Lo enseñan Ajustes y la
/// configuración inicial: la app funciona sin ella, pero hay que decir qué cambia.
enum EstadoDeIA: Equatable, Sendable, CaseIterable {
    case disponible
    /// Está apagada en los Ajustes del iPhone.
    case desactivada
    /// Activada, pero el modelo aún se está descargando.
    case descargando
    /// Este iPhone no puede usarla.
    case noCompatible
    /// No disponible por otro motivo.
    case noDisponible

    init(_ disponibilidad: SystemLanguageModel.Availability) {
        switch disponibilidad {
        case .available:
            self = .disponible
        case .unavailable(.appleIntelligenceNotEnabled):
            self = .desactivada
        case .unavailable(.modelNotReady):
            self = .descargando
        case .unavailable(.deviceNotEligible):
            self = .noCompatible
        case .unavailable:
            self = .noDisponible
        @unknown default:
            self = .noDisponible
        }
    }

    /// El de este iPhone. En las capturas y en las pruebas, que usan un modelo simulado,
    /// cuenta como disponible.
    static var actual: EstadoDeIA {
        ModoArranque.actual.enMemoria ? .disponible : EstadoDeIA(SystemLanguageModel.default.availability)
    }

    /// En pocas palabras, para la fila de Ajustes.
    var nombre: String {
        switch self {
        case .disponible: "Disponible"
        case .desactivada: "Desactivada"
        case .descargando: "Descargándose"
        case .noCompatible: "No compatible"
        case .noDisponible: "No disponible"
        }
    }

    var icono: String {
        switch self {
        case .disponible: "checkmark.circle.fill"
        case .descargando: "arrow.down.circle"
        case .desactivada, .noCompatible, .noDisponible: "exclamationmark.circle"
        }
    }

    /// Qué pasa y, si se puede hacer algo, qué.
    var explicacion: String {
        switch self {
        case .disponible:
            "Apple Intelligence está activada en este iPhone. EconoMy la usa dentro del teléfono: tus datos no salen de él."
        case .desactivada:
            "Apple Intelligence está desactivada. Si quieres usarla, actívala en los Ajustes del iPhone, en «Apple Intelligence y Siri». EconoMy funciona igual sin ella, con lo que ves abajo."
        case .descargando:
            "Apple Intelligence está activada, pero el iPhone todavía está descargando el modelo. Suele tardar un rato con wifi y el iPhone cargando. Mientras tanto, EconoMy funciona sin ella."
        case .noCompatible:
            "Este iPhone no es compatible con Apple Intelligence. EconoMy funciona igual, con lo que ves abajo."
        case .noDisponible:
            "Apple Intelligence no está disponible ahora mismo. EconoMy funciona sin ella, con lo que ves abajo."
        }
    }
}

/// Lo que cambia con Apple Intelligence y sin ella, dicho igual en todas las pantallas.
enum TextosDeIA {
    /// Lo que hace el modelo en EconoMy.
    static let conElla = [
        "Pone categoría a los comercios nuevos.",
        "Entiende frases como «45 € cena con amigos ayer», también con Siri.",
        "Lee tickets de cualquier tienda, con sus productos.",
        "Entiende las preguntas a Emy aunque las digas a tu manera.",
        "Redacta el resumen de cada mes.",
    ]

    /// Lo que hace la app en su lugar cuando no está.
    static let sinElla = [
        "Las categorías las ponen tus reglas y las que elijas tú; la app aprende de cada corrección.",
        "«Apuntar» lee el importe, la fecha y el nombre si dices la cifra con números.",
        "De los tickets de tiendas sin lector propio se leen el total, la fecha y la tarjeta.",
        "Emy responde a las preguntas habituales y a sus sugerencias.",
        "El resumen del mes llega con sus cifras, sin redactar.",
    ]

    /// Pie de «Escríbelo con tus palabras» en el formulario, sin modelo.
    static let fraseSinModelo =
        "Sin Apple Intelligence se leen el importe (con números), la fecha y el nombre; la categoría la ponen tus reglas. "
        + "Revisa los datos antes de guardar."

    /// Lo que añade Emy cuando no entiende una pregunta y no hay modelo.
    static let emySinModelo = "Sin Apple Intelligence solo entiendo las preguntas más habituales, como las de abajo."

    /// Un ticket de una tienda sin lector propio, sin modelo.
    static let ticketSinModelo =
        "Sin Apple Intelligence, de esta tienda solo se leen el total, la fecha y la tarjeta. Corrige lo que no esté bien."
}
