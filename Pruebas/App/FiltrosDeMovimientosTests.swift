import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Paso 6.11: la lista de Transacciones se puede filtrar por importe, además de por cuenta y
/// por categoría.
@MainActor
@Suite("Filtros de Transacciones")
struct FiltrosDeMovimientosTests {
    private struct Fila {
        let importe: Decimal
        let cuenta: UUID
        let categoria: UUID?
    }

    private let nomina = UUID()
    private let compartida = UUID()
    private let supermercado = UUID()

    private var filas: [Fila] {
        [
            Fila(importe: -5, cuenta: nomina, categoria: supermercado),
            Fila(importe: -10, cuenta: nomina, categoria: supermercado),
            Fila(importe: Decimal(string: "-23.40")!, cuenta: nomina, categoria: nil),
            Fila(importe: -50, cuenta: nomina, categoria: supermercado),
            Fila(importe: Decimal(string: "-50.01")!, cuenta: nomina, categoria: nil),
            Fila(importe: 30, cuenta: nomina, categoria: nil),
            Fila(importe: 100, cuenta: nomina, categoria: nil),
            Fila(importe: -20, cuenta: compartida, categoria: supermercado),
        ]
    }

    private func pasan(_ filtros: FiltrosDeMovimientos) -> [Decimal] {
        filas.filter {
            filtros.admite(cuentaID: $0.cuenta, categoriaID: $0.categoria, importe: $0.importe, compartidas: [compartida])
        }.map(\.importe)
    }

    @Test("Entre 10 y 50 € devuelve solo esas")
    func entreDiezYCincuenta() {
        let filtros = FiltrosDeMovimientos(importe: FiltroDeImporte.escrito(desde: "10", hasta: "50"))
        #expect(filtros.hayAlguno)
        // Gastos e ingresos, con los extremos dentro, y sin la cuenta compartida.
        #expect(pasan(filtros) == [-10, Decimal(string: "-23.40")!, -50, 30])
    }

    @Test("El importe se combina con la cuenta y la categoría")
    func combinado() {
        let tramo = FiltroDeImporte.escrito(desde: "10", hasta: "50")
        #expect(pasan(FiltrosDeMovimientos(categoria: supermercado, importe: tramo)) == [-10, -50])
        // Al filtrar por la cuenta compartida sí salen las suyas.
        #expect(pasan(FiltrosDeMovimientos(cuenta: compartida, importe: tramo)) == [-20])
        #expect(pasan(FiltrosDeMovimientos(cuenta: compartida, importe: FiltroDeImporte.escrito(desde: "30", hasta: ""))).isEmpty)
        // Sin filtros, todo lo personal.
        #expect(!FiltrosDeMovimientos().hayAlguno)
        #expect(pasan(FiltrosDeMovimientos()).count == 7)
    }

    @Test("Lo escrito en «Desde» y «Hasta»")
    func escrito() {
        #expect(FiltroDeImporte.escrito(desde: "", hasta: "") == nil)
        #expect(FiltroDeImporte.escrito(desde: "10", hasta: "")?.minimo == Decimal(10))
        #expect(FiltroDeImporte.escrito(desde: "10", hasta: "")?.maximo == nil)
        #expect(FiltroDeImporte.escrito(desde: "", hasta: "12,5")?.maximo == Decimal(string: "12.5"))
        // Al revés se ordenan.
        #expect(FiltroDeImporte.escrito(desde: "50", hasta: "10") == FiltroDeImporte(minimo: 10, maximo: 50))

        #expect(FiltroDeImporte.seEntiende(desde: "", hasta: ""))
        #expect(FiltroDeImporte.seEntiende(desde: "10", hasta: " "))
        #expect(!FiltroDeImporte.seEntiende(desde: "diez", hasta: "50"))
    }

    @Test("Cómo se dice el filtro en el botón y en la frase")
    func textos() throws {
        let tramo = try #require(FiltroDeImporte(minimo: 10, maximo: 50))
        #expect(tramo.texto == "entre 10 y 50 €")
        #expect(tramo.etiqueta == "10–50 €")
        #expect(FiltroDeImporte(minimo: 10, maximo: nil)?.texto == "desde 10 €")
        #expect(FiltroDeImporte(minimo: 10, maximo: nil)?.etiqueta == "Desde 10 €")
        #expect(FiltroDeImporte(minimo: nil, maximo: Decimal(string: "12.5"))?.texto == "hasta 12,5 €")
        #expect(FiltroDeImporte(minimo: 30, maximo: 30)?.etiqueta == "30 €")

        #expect(FiltrosDeMovimientos(importe: tramo).descripcion(cuenta: nil, categoria: nil) == "entre 10 y 50 €")
        #expect(FiltrosDeMovimientos(importe: tramo).descripcion(cuenta: "Nómina", categoria: "Supermercado")
            == "Supermercado en Nómina, entre 10 y 50 €")
        #expect(FiltrosDeMovimientos().descripcion(cuenta: "Nómina", categoria: nil) == "Nómina")
        #expect(FiltrosDeMovimientos().descripcion(cuenta: nil, categoria: nil) == "esa selección")
    }
}
