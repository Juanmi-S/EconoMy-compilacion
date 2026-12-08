import EconoMyCore
import Foundation
import FoundationModels

/// Respuestas fijas para las capturas de pantalla y las pruebas sin modelo.
struct ServicioIASimulado: ServicioIA {
    var disponible: Bool { true }

    private static let palabras: [(String, [String])] = [
        ("Supermercado", ["mercadona", "carrefour", "lidl", "dia", "alcampo", "consum"]),
        ("Restaurantes", ["bar", "restaurante", "tagliatella", "cafe", "cena", "comida", "pizza"]),
        ("Transporte", ["renfe", "repsol", "cepsa", "metro", "taxi", "uber", "cabify", "gasolina"]),
        ("Suscripciones", ["netflix", "spotify", "hbo", "disney", "icloud"]),
        ("Compras", ["amazon", "zara", "ikea", "decathlon"]),
    ]

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? {
        let texto = comercio.lowercased()
        let encontrada = Self.palabras.first { _, claves in claves.contains { texto.contains($0) } }?.0
        return encontrada.flatMap { nombre in categorias.first { $0 == nombre } }
    }

    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? {
        let palabras = texto.split(separator: " ").map(String.init)
        let importe = palabras.lazy.compactMap { LectorDeImportes.decimal(desde: $0) }.first.map { abs($0) }
        let ayer = texto.lowercased().contains("ayer")
        let fecha = ayer ? (Calendar.madrid.date(byAdding: .day, value: -1, to: hoy) ?? hoy) : hoy
        let comercio = palabras
            .filter { LectorDeImportes.decimal(desde: $0) == nil && !["€", "ayer", "hoy"].contains($0.lowercased()) }
            .joined(separator: " ")
        return BorradorApunte(
            importe: importe, esIngreso: texto.lowercased().contains("nómina"), fecha: fecha,
            comercio: comercio.conMayuscula,
            categoria: await sugerirCategoria(comercio: texto, importe: importe ?? 0, categorias: categorias, ejemplos: []),
            cuenta: nil)
    }

    func leerTicket(_ texto: String) async -> Ticket? {
        LectorDeTickets.leerBasico(texto, comercio: "Tienda")
    }
}
