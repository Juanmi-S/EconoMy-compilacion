import Foundation
import SwiftData

/// Primera versión del esquema. Todavía no hay datos reales en ningún iPhone, así que
/// se puede ampliar sin migrar. A partir de la primera instalación, cualquier cambio de
/// modelo crea `EsquemaV2` con una copia congelada de estos modelos y una etapa en
/// `PlanDeMigracion`. La prueba `EsquemaTests` guarda una foto de este esquema y falla si
/// alguien lo cambia sin darse cuenta.
enum EsquemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [CuentaGuardada.self, MovimientoGuardado.self, CategoriaGuardada.self, ReglaGuardada.self, TicketGuardado.self,
         PresupuestoGuardado.self, ActivoGuardado.self, OperacionGuardada.self, PrecioGuardado.self,
         PlanGuardado.self, MetaGuardada.self, MensajeEmyGuardado.self, AliasEmyGuardado.self,
         LoteGuardado.self, AjusteRecurrenteGuardado.self]
    }
}
