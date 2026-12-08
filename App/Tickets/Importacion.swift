import EconoMyCore
import SwiftData
import SwiftUI

/// Una importación pendiente de revisar (para presentarla con `.sheet(item:)`).
struct Importacion: Identifiable {
    let id = UUID()
    let fuente: FuenteTicket
}
