import EconoMyCore
import Foundation
import FoundationModels

enum IA {
    /// El servicio de la app: simulado en las capturas y en las pruebas (el simulador no tiene el modelo),
    /// Foundation Models en el iPhone.
    static var actual: any ServicioIA {
        ModoArranque.actual.enMemoria ? ServicioIASimulado() : ServicioIAFoundation()
    }
}
