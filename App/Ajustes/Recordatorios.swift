import Foundation

/// Notificación local para recordar la copia de seguridad semanal.
enum Recordatorios {
    static let idCopia = "recordatorio-copia"

    /// Pregunta si hace falta. Se llama cuando el usuario activa un aviso.
    static func pedirPermiso(centro: any CentroDeAvisos = Avisos.centro) async -> Bool {
        await centro.puedeAvisar()
    }

    /// El aviso de la copia: 7 días después de la última, y después cada semana (el mismo día y a
    /// la misma hora) mientras no haya otra copia: al hacerla se vuelve a programar desde ella.
    static func avisoDeCopia(desde ultimaCopia: Date, ahora: Date = .now) -> Aviso {
        let segundos = max(60, ultimaCopia.addingTimeInterval(7 * 24 * 3600).timeIntervalSince(ahora))
        return Aviso(
            id: idCopia, titulo: "Copia de seguridad",
            cuerpo: "Hace una semana o más de tu última copia de EconoMy. Haz una nueva para no perder tus datos.",
            espera: segundos, conSonido: false, repetirCadaSemana: true)
    }

    /// Programa el aviso de la copia. Devuelve `false` si iOS no deja avisar o no lo ha
    /// podido programar.
    @discardableResult
    static func programarCopia(
        desde ultimaCopia: Date, ahora: Date = .now, centro: any CentroDeAvisos = Avisos.centro
    ) async -> Bool {
        centro.cancelar([idCopia])
        guard await centro.puedeAvisar() else { return false }
        do {
            try await centro.programar(avisoDeCopia(desde: ultimaCopia, ahora: ahora))
            return true
        } catch {
            return false
        }
    }

    static func cancelarCopia(centro: any CentroDeAvisos = Avisos.centro) {
        centro.cancelar([idCopia])
    }
}
