import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Un modelo que contesta con la cifra que se le diga, venga de la frase o no.
struct IAQueDaUnaCifra: ServicioIA {
    let importe: Decimal

    var disponible: Bool { true }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? { nil }
    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? {
        BorradorApunte(importe: importe, esIngreso: false, fecha: hoy, comercio: "Cena", categoria: nil, cuenta: nil)
    }
    func leerTicket(_ texto: String) async -> Ticket? { nil }
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? { nil }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}

/// Auditoría, I3: el modelo interpreta, nunca decide cifras. Su importe solo vale si la cifra
/// está en la frase; si no, manda el de las reglas del núcleo o queda vacío.
@MainActor
@Suite("El importe de «Apuntar» sale de la frase, no del modelo", .serialized)
struct ImporteDeLaFraseTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12)) ?? .now

    private func leer(_ frase: String, modelo: Decimal) async -> ApuntePorFrase.Lectura {
        await ApuntePorFrase.leer(frase, hoy: hoy, categorias: [], cuentas: [], ia: IAQueDaUnaCifra(importe: modelo))
    }

    @Test("Una cifra del modelo que no está en la frase se descarta y se usa la de las reglas")
    func cifraInventada() async {
        let lectura = await leer("45 € cena", modelo: 54)
        #expect(lectura.borrador.importe == 45)
        // Lo demás sí lo ha entendido el modelo.
        #expect(lectura.conModelo)
        #expect(lectura.borrador.comercio == "Cena")

        let varias = await leer("35 de gasolina y 5 de propina", modelo: 40)
        #expect(varias.borrador.importe == 35)

        let decimales = await leer("12,50 € café", modelo: 1250)
        #expect(decimales.borrador.importe == Decimal(string: "12.5"))
    }

    @Test("Una cifra del modelo que sí dice la frase se acepta, aunque no sea la primera")
    func cifraDeLaFrase() async {
        #expect(await leer("35 de gasolina y 5 de propina", modelo: 5).borrador.importe == 5)
        #expect(await leer("12,50 € café", modelo: Decimal(string: "12.5") ?? 0).borrador.importe == Decimal(string: "12.5"))
        #expect(await leer("45 € cena", modelo: 45).borrador.importe == 45)
    }

    @Test("Si la frase no dice ninguna cifra con números, el campo queda vacío y no se apunta nada")
    func cifraEnLetra() async {
        let lectura = await leer("apunta doce cincuenta en el súper", modelo: Decimal(string: "12.5") ?? 0)
        #expect(lectura.borrador.importe == nil)

        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let resultado = await ApuntePorFrase.apuntar(
            "apunta doce cincuenta en el súper", hoy: hoy, ia: IAQueDaUnaCifra(importe: Decimal(string: "12.5") ?? 0),
            en: contexto)
        #expect(resultado == .sinImporte)
        #expect(contexto.leer(FetchDescriptor<MovimientoGuardado>()).isEmpty)
    }

    @Test("Al apuntar, lo que se guarda es la cifra de la frase y no la del modelo")
    func apuntarConCifraInventada() async throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let resultado = await ApuntePorFrase.apuntar("45 € cena", hoy: hoy, ia: IAQueDaUnaCifra(importe: 54), en: contexto)
        guard case let .apuntado(movimiento, _) = resultado else {
            Issue.record("No se ha apuntado: \(resultado)")
            return
        }
        #expect(movimiento.importe == -45)
        #expect(try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.importe) == [-45])
    }
}
