import Foundation
import Observation
import SwiftData

/// El último error al guardar o al leer, para enseñarlo en una alerta (en `VistaRaiz`) en vez
/// de callarlo.
@MainActor
@Observable
final class ErroresDeGuardado {
    static let compartido = ErroresDeGuardado()

    /// El título de la alerta.
    var titulo = ErroresDeGuardado.tituloAlGuardar
    var mensaje: String?

    static let tituloAlGuardar = "No se ha podido guardar"
    static let tituloAlLeer = "No se han podido leer tus datos"

    /// El texto de siempre, o el de quien sabe decir mejor qué no se ha guardado.
    func alGuardar(_ error: any Error, mensaje: String? = nil) {
        titulo = Self.tituloAlGuardar
        self.mensaje = mensaje ?? Self.textoAlGuardar
        // El dominio y el número del error no se enseñan aquí: quedan en Ajustes → Diagnóstico.
        Diagnostico.compartido.error(.guardar, error)
    }

    static let textoAlGuardar = "El último cambio no se ha guardado y se ha deshecho. Vuelve a intentarlo y, si sigue "
        + "pasando, haz una copia de seguridad desde Ajustes."

    /// Un aviso que no es un error y que tiene que verse aunque la pantalla que lo da
    /// desaparezca (por ejemplo, tras restaurar una copia).
    func avisar(titulo: String, mensaje: String) {
        self.titulo = titulo
        self.mensaje = mensaje
    }

    func alLeer(_ error: any Error) {
        titulo = Self.tituloAlLeer
        mensaje = "Lo que ves puede estar incompleto. Cierra EconoMy y vuelve a abrirla."
        Diagnostico.compartido.error(.leer, error)
    }
}

/// Tras sustituir todos los datos de golpe (restaurar una copia), las pantallas abiertas siguen
/// enseñando cuentas y transacciones que ya no existen, y leer un dato borrado cierra la app.
/// Al subir la generación, la app vuelve a montar sus pantallas desde Inicio.
@MainActor
@Observable
final class ReinicioDePantallas {
    static let compartido = ReinicioDePantallas()

    private(set) var generacion = 0

    func reiniciar() {
        generacion += 1
    }
}

extension ModelContext {
    /// El único guardado de la app. Si falla, lo dice con una alerta y deshace lo que no se
    /// ha guardado: lo que se ve vuelve a ser lo que hay en el almacén. Devuelve si se guardó.
    ///
    /// `guardado` solo se cambia en las pruebas, para provocar el fallo.
    @MainActor
    @discardableResult
    func guardar(con guardado: (ModelContext) throws -> Void = { try $0.save() }) -> Bool {
        do {
            try guardado(self)
            return true
        } catch {
            rollback()
            ErroresDeGuardado.compartido.alGuardar(error)
            return false
        }
    }

    /// La única lectura de la app fuera de las pantallas. Si falla, lo dice con una alerta:
    /// una lista vacía sin aviso se convertiría en «0 €».
    ///
    /// `lectura` solo se cambia en las pruebas, para provocar el fallo.
    @MainActor
    func leer<Modelo: PersistentModel>(
        _ descriptor: FetchDescriptor<Modelo>,
        con lectura: (ModelContext, FetchDescriptor<Modelo>) throws -> [Modelo] = { try $0.fetch($1) }
    ) -> [Modelo] {
        do {
            return try lectura(self, descriptor)
        } catch {
            ErroresDeGuardado.compartido.alLeer(error)
            return []
        }
    }

    /// Cuántos hay, con el mismo aviso que `leer` si falla.
    @MainActor
    func contar<Modelo: PersistentModel>(_ descriptor: FetchDescriptor<Modelo>) -> Int {
        do {
            return try fetchCount(descriptor)
        } catch {
            ErroresDeGuardado.compartido.alLeer(error)
            return 0
        }
    }
}
