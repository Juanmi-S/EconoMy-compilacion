import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Auditoría, I4: guardar dos veces la misma revisión (un doble toque en «Importar») no puede
/// repetir ids, ni crear un segundo lote, ni dejar una copia de seguridad que no se pueda restaurar.
@MainActor
@Suite("Importar dos veces la misma revisión", .serialized)
struct ImportarSinDuplicarTests {
    private let cuenta = Cuenta(nombre: "Nómina", fechaSaldoInicial: ImportarSinDuplicarTests.dia(1))

    nonisolated private static func dia(_ numero: Int) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: numero, hour: 12)) ?? .now
    }

    @Test("Guardar la misma revisión dos veces no repite ids, ni crea otro lote, y la copia se puede restaurar")
    func idempotente() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        contexto.insert(CuentaGuardada(cuenta))
        let pago = Movimiento(
            fecha: Self.dia(3), importe: -12, conceptoOriginal: "BAR", comercio: "Bar Central",
            origen: .applePay, estado: .porRevisar, cuentaID: cuenta.id)
        contexto.insert(MovimientoGuardado(pago))
        try contexto.save()

        let linea = LineaExtracto(fecha: Self.dia(4), importe: -12, concepto: "COMPRA BAR CENTRAL")
        let nuevo = Movimiento(
            fecha: Self.dia(5), importe: -30, conceptoOriginal: "RECIBO LUZ", comercio: "Luz",
            origen: .importacion, estado: .porRevisar, cuentaID: cuenta.id)
        let revisada = ImportacionRevisada(
            crear: [nuevo], respaldar: [Emparejamiento(movimientoID: pago.id, linea: linea, dias: 1)])

        let primera = try Importador.guardar(revisada, cuenta: cuenta.id, archivo: "a.csv", ahora: Self.dia(6), en: contexto)
        let segunda = try Importador.guardar(revisada, cuenta: cuenta.id, archivo: "a.csv", ahora: Self.dia(6), en: contexto)

        #expect(primera == 1)
        #expect(segunda == 0)
        let ids = try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.id)
        #expect(ids.count == 2)
        #expect(Set(ids).count == ids.count)
        let lotes = try contexto.fetch(FetchDescriptor<LoteGuardado>())
        #expect(lotes.count == 1)
        #expect(lotes.first?.nucleo.creadas == 1)
        // Lo que la app deja guardar, la copia lo restaura.
        try Copias.crear(contexto: contexto).validar()
    }

    @Test("El botón de importar no admite un segundo toque, ni se activa sin nada que guardar")
    func botonConProteccion() {
        #expect(VistaRevisarImportacion.sePuedeImportar(nuevas: 2, yaEstaban: 0, importando: false))
        #expect(VistaRevisarImportacion.sePuedeImportar(nuevas: 0, yaEstaban: 1, importando: false))
        #expect(!VistaRevisarImportacion.sePuedeImportar(nuevas: 2, yaEstaban: 1, importando: true))
        #expect(!VistaRevisarImportacion.sePuedeImportar(nuevas: 0, yaEstaban: 0, importando: false))
    }
}
