import EconoMyCore
import Foundation
import FoundationModels
import SwiftData
import Testing
@testable import EconoMy

/// Un modelo que está, pero no entiende la frase.
struct IAQueNoEntiende: ServicioIA {
    var disponible: Bool { true }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? { nil }
    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? { nil }
    func leerTicket(_ texto: String) async -> Ticket? { nil }
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? { nil }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}

/// Un modelo que tarda demasiado en contestar.
struct IAQueTarda: ServicioIA {
    var disponible: Bool { true }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? { nil }
    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? {
        try? await Task.sleep(for: .seconds(5))
        return BorradorApunte(importe: 999, esIngreso: false, fecha: hoy, comercio: "Tarde", categoria: nil, cuenta: nil)
    }
    func leerTicket(_ texto: String) async -> Ticket? { nil }
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? { nil }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}

/// Paso 6.8: sin Apple Intelligence la app lo explica y «Apuntar» lee la frase con reglas.
@MainActor
@Suite("Sin Apple Intelligence", .serialized)
struct SinAppleIntelligenceTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12)) ?? .now

    private struct Base {
        let contexto: ModelContext
        let nomina: Cuenta
        let ahorro: Cuenta
        let categorias: [Categoria]
    }

    private func base() -> Base {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let inicio = Calendar.madrid.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? .now
        let nomina = Cuenta(nombre: "Nómina", fechaSaldoInicial: inicio)
        let ahorro = Cuenta(nombre: "Ahorro", fechaSaldoInicial: inicio)
        contexto.insert(CuentaGuardada(nomina, orden: 0))
        contexto.insert(CuentaGuardada(ahorro, orden: 1))
        let categorias = Categoria.iniciales()
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        try? contexto.save()
        return Base(contexto: contexto, nomina: nomina, ahorro: ahorro, categorias: categorias)
    }

    private func guardados(_ base: Base) -> [Movimiento] {
        base.contexto.leer(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
    }

    private func apuntado(_ resultado: ApuntePorFrase.Resultado) throws -> (movimiento: Movimiento, conModelo: Bool) {
        guard case let .apuntado(movimiento, conModelo) = resultado else {
            Issue.record("No se ha apuntado: \(resultado)")
            throw CancellationError()
        }
        return (movimiento, conModelo)
    }

    // MARK: Apuntar

    @Test("Con el modelo no disponible, «Apuntar» lee la frase con las reglas y la guarda por revisar")
    func apuntarSinModelo() async throws {
        let base = base()
        let resultado = await ApuntePorFrase.apuntar(
            "45 € cena con amigos ayer", hoy: hoy, ia: IAApagada(), en: base.contexto)
        let (movimiento, conModelo) = try apuntado(resultado)

        #expect(!conModelo)
        #expect(movimiento.importe == Decimal(-45))
        #expect(movimiento.comercio == "Cena con amigos")
        let ayer = try #require(Calendar.madrid.date(byAdding: .day, value: -1, to: hoy))
        #expect(movimiento.fecha == ayer)
        #expect(movimiento.origen == .texto)
        #expect(movimiento.estado == .porRevisar)
        #expect(movimiento.conceptoOriginal == "45 € cena con amigos ayer")
        #expect(movimiento.cuentaID == base.nomina.id)
        #expect(movimiento.categoriaID == nil)
        #expect(guardados(base).map(\.id) == [movimiento.id])

        let dicho = ApuntePorFrase.dialogo(resultado, hayModelo: false)
        #expect(dicho.hasPrefix("Apuntado como gasto:"))
        #expect(dicho.contains("Cena con amigos"))
        #expect(dicho.contains("sin categoría"))
    }

    @Test("Sin modelo, la categoría la pone una regla del usuario, y la cuenta, la que diga la frase")
    func reglaYCuenta() async throws {
        let base = base()
        let ocio = base.categorias[3].id
        base.contexto.insert(ReglaGuardada(Regla(patron: "cena", categoriaID: ocio)))
        try base.contexto.save()

        let resultado = await ApuntePorFrase.apuntar(
            "30 € cena con la tarjeta Ahorro", hoy: hoy, ia: IAApagada(), en: base.contexto)
        let (movimiento, _) = try apuntado(resultado)
        #expect(movimiento.comercio == "Cena")
        #expect(movimiento.categoriaID == ocio)
        #expect(movimiento.origenCategoria == .regla)
        #expect(movimiento.cuentaID == base.ahorro.id)
        #expect(movimiento.fecha == hoy)
        #expect(ApuntePorFrase.dialogo(resultado, hayModelo: false).hasSuffix("Revísalo en EconoMy."))
    }

    @Test("Un ingreso, y una frase que solo dice la cifra")
    func ingresoYSoloCifra() async throws {
        let base = base()
        let nomina = await ApuntePorFrase.apuntar("nómina 1500", hoy: hoy, ia: IAApagada(), en: base.contexto)
        let (ingreso, _) = try apuntado(nomina)
        #expect(ingreso.importe == Decimal(1500))
        #expect(ingreso.comercio == "Nómina")
        #expect(ApuntePorFrase.dialogo(nomina, hayModelo: false).hasPrefix("Apuntado como ingreso:"))

        let soloCifra = await ApuntePorFrase.apuntar("45 €", hoy: hoy, ia: IAApagada(), en: base.contexto)
        let (gasto, _) = try apuntado(soloCifra)
        #expect(gasto.importe == Decimal(-45))
        #expect(gasto.comercio == "Gasto")
        #expect(guardados(base).count == 2)
    }

    @Test("Sin cifra no se apunta nada y se dice claro por qué")
    func sinImporte() async {
        let base = base()
        let resultado = await ApuntePorFrase.apuntar("cena con amigos ayer", hoy: hoy, ia: IAApagada(), en: base.contexto)
        #expect(resultado == .sinImporte)
        #expect(guardados(base).isEmpty)

        let sinModelo = ApuntePorFrase.dialogo(resultado, hayModelo: false)
        #expect(sinModelo.contains("Sin Apple Intelligence"))
        #expect(sinModelo.contains("con números"))
        let conModelo = ApuntePorFrase.dialogo(resultado, hayModelo: true)
        #expect(!conModelo.contains("Sin Apple Intelligence"))
        #expect(conModelo.contains("No he encontrado el importe"))
    }

    @Test("Si el modelo está pero no entiende la frase o tarda demasiado, la leen las reglas")
    func modeloQueFalla() async throws {
        let base = base()
        let noEntiende = await ApuntePorFrase.apuntar(
            "12,50 € café", hoy: hoy, ia: IAQueNoEntiende(), en: base.contexto)
        let (cafe, conModelo) = try apuntado(noEntiende)
        #expect(!conModelo)
        #expect(cafe.importe == Decimal(string: "-12.5"))
        #expect(cafe.comercio == "Café")

        let lenta = await ApuntePorFrase.leer(
            "8 € pan", hoy: hoy, categorias: [], cuentas: [], ia: IAQueTarda(), limite: 0.2)
        #expect(!lenta.conModelo)
        #expect(lenta.borrador.importe == Decimal(8))
        #expect(lenta.borrador.comercio == "Pan")
    }

    @Test("Con el modelo, la frase la entiende el modelo")
    func conModelo() async throws {
        let base = base()
        let resultado = await ApuntePorFrase.apuntar(
            "45 € cena con amigos ayer", hoy: hoy, ia: ServicioIASimulado(), en: base.contexto)
        let (movimiento, conModelo) = try apuntado(resultado)
        #expect(conModelo)
        #expect(movimiento.importe == Decimal(-45))
        #expect(movimiento.estado == .porRevisar)
    }

    // MARK: Lo que dicen las pantallas

    @Test("Cada estado de Apple Intelligence tiene su nombre y su explicación")
    func estados() {
        #expect(EstadoDeIA(.available) == .disponible)
        #expect(EstadoDeIA(.unavailable(.deviceNotEligible)) == .noCompatible)
        #expect(EstadoDeIA(.unavailable(.appleIntelligenceNotEnabled)) == .desactivada)
        #expect(EstadoDeIA(.unavailable(.modelNotReady)) == .descargando)

        for estado in EstadoDeIA.allCases {
            #expect(!estado.nombre.isEmpty)
            #expect(!estado.icono.isEmpty)
            // Sin ella, siempre se dice que la app sigue funcionando.
            #expect(estado == .disponible || estado.explicacion.contains("funciona"))
        }
        #expect(Set(EstadoDeIA.allCases.map(\.nombre)).count == EstadoDeIA.allCases.count)
        #expect(EstadoDeIA.desactivada.explicacion.contains("Apple Intelligence y Siri"))
        #expect(TextosDeIA.conElla.count == TextosDeIA.sinElla.count)
    }

    @Test("Emy dice que sin Apple Intelligence solo entiende las preguntas habituales")
    func emy() {
        let datos = DatosEmy(cuentas: [], movimientos: [], categorias: Categoria.iniciales())
        let desconocida = Consulta(tipo: .desconocida)

        let sinModelo = ServicioEmy.responder(desconocida, datos: datos, hoy: hoy, voz: .cercana, ia: IAApagada())
        #expect(sinModelo.texto.hasSuffix(TextosDeIA.emySinModelo))

        let conModelo = ServicioEmy.responder(desconocida, datos: datos, hoy: hoy, voz: .cercana, ia: ServicioIASimulado())
        #expect(!conModelo.texto.contains("Sin Apple Intelligence"))

        // Si la ha entendido, no hay nada que explicar.
        let entendida = ServicioEmy.responder(Consulta(tipo: .recurrentes), datos: datos, hoy: hoy, voz: .cercana, ia: IAApagada())
        #expect(!entendida.texto.contains("Sin Apple Intelligence"))
    }

    @Test("Un ticket de una tienda sin lector propio dice por qué se lee tan poco")
    func ticket() {
        let ticket = Ticket(comercio: "Tienda", fecha: hoy, total: 10, lineas: [])
        #expect(VistaImportarTicket.explicacion(
            .basico, ticket: ticket, sinFechaLeida: false, totalValido: true, hayModelo: false) == TextosDeIA.ticketSinModelo)
        #expect(!VistaImportarTicket.explicacion(
            .basico, ticket: ticket, sinFechaLeida: false, totalValido: true, hayModelo: true).contains("Sin Apple Intelligence"))
        #expect(TextosDeIA.fraseSinModelo.contains("con números"))
    }
}
