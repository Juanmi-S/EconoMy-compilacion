import Foundation

/// Cuándo hay que pedir Face ID (PRD, SEG-1): al abrir la app y al volver a ella después de
/// un minuto en segundo plano.
///
/// El tiempo se cuenta con un reloj que solo avanza (`ContinuousClock`): sigue corriendo con el
/// iPhone dormido y no depende de la hora del iPhone, así que atrasarla no evita el bloqueo.
public struct EstadoDeBloqueo: Equatable, Sendable {
    /// El tiempo en segundo plano a partir del cual se vuelve a pedir Face ID.
    public static let margenDeSerie: Duration = .seconds(60)

    /// El ajuste «Bloquear con Face ID». Apagado, la app no se bloquea nunca.
    public private(set) var activado: Bool
    public private(set) var bloqueada: Bool
    public let margen: Duration

    /// Cuándo pasó la app a segundo plano, si sigue allí.
    public private(set) var salida: ContinuousClock.Instant?
    /// Un archivo que llegó con «Abrir en EconoMy» mientras la app estaba bloqueada.
    public private(set) var urlPendiente: URL?

    /// La app arranca bloqueada si el bloqueo está activado.
    public init(activado: Bool, margen: Duration = EstadoDeBloqueo.margenDeSerie) {
        self.activado = activado
        self.bloqueada = activado
        self.margen = margen
    }

    /// La app pasa a segundo plano. Si ya estaba allí, cuenta desde la primera vez.
    public mutating func saleAlFondo(en instante: ContinuousClock.Instant) {
        if salida == nil { salida = instante }
    }

    /// Antes de enseñar nada: si la app lleva fuera el margen o más, se bloquea. Devuelve si
    /// está bloqueada. No da la vuelta por terminada: se puede llamar varias veces.
    @discardableResult
    public mutating func comprobar(en instante: ContinuousClock.Instant) -> Bool {
        guard activado else {
            bloqueada = false
            return false
        }
        if let salida {
            let fuera = salida.duration(to: instante)
            // Un tiempo negativo no puede darse con este reloj; si se diera, se bloquea.
            if fuera >= margen || fuera < .zero { bloqueada = true }
        }
        return bloqueada
    }

    /// La app vuelve a estar delante. Devuelve si está bloqueada.
    @discardableResult
    public mutating func vuelve(en instante: ContinuousClock.Instant) -> Bool {
        let resultado = comprobar(en: instante)
        salida = nil
        return resultado
    }

    /// El dueño se ha identificado. Devuelve el archivo que estaba esperando, si lo había.
    @discardableResult
    public mutating func desbloquear() -> URL? {
        bloqueada = false
        defer { urlPendiente = nil }
        return urlPendiente
    }

    /// Cambia el ajuste. Activarlo no bloquea en el momento; apagarlo quita el bloqueo.
    public mutating func activar(_ activado: Bool) {
        self.activado = activado
        if !activado { bloqueada = false }
    }

    /// Llega un archivo con «Abrir en EconoMy». Devuelve el archivo si se puede abrir ya; si la
    /// app está bloqueada (o le toca bloquearse), lo guarda hasta que se desbloquee y devuelve `nil`.
    public mutating func recibir(_ url: URL, en instante: ContinuousClock.Instant) -> URL? {
        guard comprobar(en: instante) else { return url }
        urlPendiente = url
        return nil
    }
}
