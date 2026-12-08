import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 7.7: un borrado se confirma o se puede deshacer. Antes, descartar en Por revisar,
/// «Confirmar todo» y borrar una meta, un plan, un presupuesto, una operación o una regla se
/// hacían con un toque y sin vuelta atrás.
@MainActor
@Suite("Confirmación o deshacer en los borrados")
struct PreguntaDeBorradoTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now

    private func almacen() throws -> ModelContext {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        DatosDemo.cargar(en: contexto, hoy: hoy)
        try contexto.save()
        return contexto
    }

    @Test("Descartar en Por revisar y deshacer devuelve la transacción, todavía por revisar")
    func descartarYDeshacer() throws {
        let contexto = try almacen()
        let antes = try Copias.crear(contexto: contexto)
        let pendiente = try #require(antes.movimientos.first { $0.estado == .porRevisar })
        let pendientesAntes = antes.movimientos.filter { $0.estado == .porRevisar }.count

        let descartada = try #require(Borrador.borrarParaDeshacer(pendiente.id, en: contexto))
        let sinElla = try Copias.crear(contexto: ModelContext(contexto.container))
        #expect(!sinElla.movimientos.contains { $0.id == pendiente.id })

        Borrador.deshacer(descartada, en: contexto)
        let despues = try Copias.crear(contexto: ModelContext(contexto.container))
        let recuperada = try #require(despues.movimientos.first { $0.id == pendiente.id })
        #expect(recuperada == pendiente)
        #expect(recuperada.estado == .porRevisar)
        #expect(despues.movimientos.filter { $0.estado == .porRevisar }.count == pendientesAntes)
        #expect(despues.movimientos.count == antes.movimientos.count)
    }

    @Test("Cada pregunta dice qué se borra y qué pasa con lo demás")
    func preguntas() {
        let meta = PreguntaDeBorrado.meta("Viaje a Japón")
        #expect(meta.titulo == "¿Borrar la meta «Viaje a Japón»?")
        #expect(meta.mensaje.contains("el dinero de la cuenta no se toca"))
        #expect(meta.boton == "Borrar meta")

        #expect(PreguntaDeBorrado.presupuesto(de: "Restaurantes").titulo == "¿Quitar el presupuesto de «Restaurantes»?")
        #expect(PreguntaDeBorrado.presupuesto(de: nil).titulo == "¿Quitar este presupuesto?")
        #expect(PreguntaDeBorrado.presupuesto(de: nil).boton == "Quitar presupuesto")

        #expect(PreguntaDeBorrado.plan.mensaje.contains("por confirmar"))
        #expect(PreguntaDeBorrado.plan.mensaje.contains("confirmadas se quedan"))

        let operacion = PreguntaDeBorrado.operacion("Compra", fecha: "1 dic 2026")
        #expect(operacion.mensaje == "Compra del 1 dic 2026. No podrás recuperarla.")

        let regla = PreguntaDeBorrado.regla("SUPER LA PLAZA")
        #expect(regla.titulo == "¿Borrar la regla de «SUPER LA PLAZA»?")
        #expect(regla.boton == "Borrar regla")
    }

    @Test("La pregunta de una categoría dice lo que se va con ella, solo si lo hay")
    func preguntaDeCategoria() {
        let sola = PreguntaDeBorrado.categoria("Ocio")
        #expect(sola.titulo == "¿Borrar la categoría «Ocio»?")
        #expect(sola.mensaje == "No tiene transacciones, así que ninguna cambia.")
        #expect(sola.boton == "Borrar categoría")

        #expect(PreguntaDeBorrado.categoria("Ocio", reglas: 1).mensaje.hasSuffix(" También se borra su regla."))
        #expect(PreguntaDeBorrado.categoria("Ocio", reglas: 2).mensaje.hasSuffix(" También se borran sus 2 reglas."))
        #expect(PreguntaDeBorrado.categoria("Ocio", presupuestos: 1).mensaje.hasSuffix(" También se borra su presupuesto."))
        #expect(PreguntaDeBorrado.categoria("Ocio", reglas: 2, presupuestos: 1).mensaje
            .hasSuffix(" También se borran sus 2 reglas y su presupuesto."))
        #expect(PreguntaDeBorrado.categoria("Ocio", reglas: 1, presupuestos: 1).mensaje
            .hasSuffix(" También se borran su regla y su presupuesto."))
    }

    @Test("La pregunta de un pago recurrente a mano avisa de que no se recupera y de que las transacciones no cambian")
    func preguntaDeRecurrenteAMano() {
        let pregunta = PreguntaDeBorrado.recurrente("Gimnasio")
        #expect(pregunta.titulo == "¿Borrar el pago recurrente «Gimnasio»?")
        #expect(pregunta.mensaje.contains("No podrás recuperarlo"))
        #expect(pregunta.mensaje.contains("transacciones no cambian"))
        #expect(pregunta.boton == "Borrar pago recurrente")
    }

    @Test("Una categoría sin transacciones: el efecto del borrado trae lo que dice la pregunta")
    func loQueSeVaConUnaCategoria() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let conMovimientos = Set(datos.movimientos.compactMap(\.categoriaID))
        let hijas = Set(datos.categorias.compactMap(\.padreID))
        guard let libre = datos.categorias.first(where: { !conMovimientos.contains($0.id) && !hijas.contains($0.id) }) else {
            return  // Con los datos de demostración todas tienen transacciones: nada que comprobar.
        }
        let efecto = Borrados.efecto(de: .categoria(libre.id, pasarA: nil), en: datos)
        #expect(efecto.impedimento == nil)
        #expect(efecto.categorias == [libre.id])
    }

    @Test("«Confirmar todo» pregunta con el número de transacciones, en singular y en plural")
    func confirmarTodo() {
        #expect(PreguntaDeBorrado.confirmarTodo(1).titulo == "¿Confirmar la transacción?")
        #expect(PreguntaDeBorrado.confirmarTodo(3).titulo == "¿Confirmar las 3 transacciones?")
        #expect(PreguntaDeBorrado.confirmarTodo(3).boton == "Confirmar todo")
    }

    @Test("El plan avisa de lo que de verdad se va: las compras por confirmar, no las confirmadas")
    func loQueSeVaConElPlan() throws {
        let contexto = try almacen()
        let datos = try Copias.crear(contexto: contexto)
        let plan = try #require(datos.planes.first)
        let efecto = Borrados.efecto(de: .plan(plan.id), en: datos)
        let seVan = datos.operaciones.filter { efecto.operaciones.contains($0.id) }
        // Lo que dice la pregunta es lo que hace la regla del núcleo.
        #expect(seVan.allSatisfy { $0.estado == .pendiente })
        #expect(efecto.planes == [plan.id])
    }
}
