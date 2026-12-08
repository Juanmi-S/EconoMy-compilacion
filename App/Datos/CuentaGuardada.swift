import EconoMyCore
import Foundation
import SwiftData

// Modelos de SwiftData. Cumplen las reglas de CloudKit (todas las propiedades tienen
// valor por defecto, ningún atributo es único y no hay relaciones obligatorias) para
// poder activar iCloud más adelante sin migrar. Las referencias entre entidades son
// UUID, igual que en el núcleo, y cada modelo se convierte a su tipo del núcleo con
// `nucleo` para hacer los cálculos.

@Model
final class CuentaGuardada {
    var id: UUID = UUID()
    var nombre: String = ""
    var entidad: String = ""
    var tipoRaw: String = TipoCuenta.corriente.rawValue
    var saldoInicial: Decimal = 0
    var fechaSaldoInicial: Date = Date()
    /// Las tarjetas, en JSON. Guardadas como lista de estructuras dependían de cómo las
    /// trocea SwiftData, y cambiar `Tarjeta` habría obligado a migrar.
    var tarjetasJSON: Data = Data()
    var archivada: Bool = false
    var orden: Int = 0
    var compartida: Bool = false
    var porcentajePropio: Decimal? = nil
    var iban: String = ""
    /// Las columnas que el usuario asignó a mano al importar (ver `Cuenta.mapaDeColumnas`), en JSON.
    var mapaDeColumnasJSON: Data? = nil

    init(_ cuenta: Cuenta, orden: Int = 0) {
        id = cuenta.id
        nombre = cuenta.nombre
        entidad = cuenta.entidad
        tipoRaw = cuenta.tipo.rawValue
        saldoInicial = cuenta.saldoInicial
        fechaSaldoInicial = cuenta.fechaSaldoInicial
        tarjetasJSON = Self.enJSON(cuenta.tarjetas)
        archivada = cuenta.archivada
        compartida = cuenta.compartida
        porcentajePropio = cuenta.porcentajePropio
        iban = cuenta.iban
        mapaDeColumnasJSON = cuenta.mapaDeColumnas.map(Self.enJSON)
        self.orden = orden
    }

    var tarjetas: [Tarjeta] {
        get { (try? JSONDecoder().decode([Tarjeta].self, from: tarjetasJSON)) ?? [] }
        set { tarjetasJSON = Self.enJSON(newValue) }
    }

    var mapaDeColumnas: MapaDeColumnas? {
        get { mapaDeColumnasJSON.flatMap { try? JSONDecoder().decode(MapaDeColumnas.self, from: $0) } }
        set { mapaDeColumnasJSON = newValue.map(Self.enJSON) }
    }

    /// Son tipos de texto y números: codificarlos no falla.
    private static func enJSON(_ valor: some Encodable) -> Data {
        (try? JSONEncoder().encode(valor)) ?? Data()
    }

    var tipo: TipoCuenta {
        get { TipoCuenta(rawValue: tipoRaw) ?? .corriente }
        set { tipoRaw = newValue.rawValue }
    }

    var nucleo: Cuenta {
        Cuenta(
            id: id, nombre: nombre, entidad: entidad, tipo: tipo,
            saldoInicial: saldoInicial, fechaSaldoInicial: fechaSaldoInicial,
            tarjetas: tarjetas, archivada: archivada,
            compartida: compartida, porcentajePropio: porcentajePropio,
            iban: iban, mapaDeColumnas: mapaDeColumnas)
    }
}
