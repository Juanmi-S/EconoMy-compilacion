import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 4.2: un único guardado y una única lectura. Si fallan, lo dicen con la alerta; un
/// guardado que falla deja los datos como estaban.
@MainActor
@Suite("Guardado y lectura", .serialized)
struct GuardadoTests {
    private let dia = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now
    private let fallo = NSError(domain: "Prueba", code: 7)

    private func movimiento(_ comercio: String, _ importe: Decimal) -> Movimiento {
        Movimiento(fecha: dia, importe: importe, comercio: comercio, estado: .porRevisar)
    }

    /// Un almacén con dos transacciones ya guardadas.
    private func preparar() throws -> ModelContext {
        ErroresDeGuardado.compartido.mensaje = nil
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        contexto.insert(MovimientoGuardado(movimiento("Super La Plaza", -30)))
        contexto.insert(MovimientoGuardado(movimiento("Bar Central", -9)))
        try contexto.save()
        return contexto
    }

    private func guardados(_ contexto: ModelContext) throws -> [String] {
        try contexto.fetch(FetchDescriptor<MovimientoGuardado>(sortBy: [SortDescriptor(\.comercio)]))
            .map { "\($0.comercio) \($0.importe) \($0.estadoRaw)" }
    }

    @Test("Un guardado que va bien no avisa de nada")
    func guardadoCorrecto() throws {
        let contexto = try preparar()
        contexto.insert(MovimientoGuardado(movimiento("Librería", -12)))
        #expect(contexto.guardar())
        #expect(ErroresDeGuardado.compartido.mensaje == nil)
        #expect(!contexto.hasChanges)
        #expect(try guardados(contexto).count == 3)
    }

    @Test("Un guardado que falla deja el mensaje en la alerta y los datos como estaban")
    func guardadoQueFalla() throws {
        let contexto = try preparar()
        let antes = try guardados(contexto)
        let todos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>(sortBy: [SortDescriptor(\.comercio)]))

        // Un alta, un cambio y un borrado a la vez.
        contexto.insert(MovimientoGuardado(movimiento("Librería", -12)))
        todos[0].importe = -99
        todos[0].estado = .confirmado
        contexto.delete(todos[1])

        let guardado = contexto.guardar { _ in throw fallo }
        #expect(!guardado)
        let mensaje = try #require(ErroresDeGuardado.compartido.mensaje)
        #expect(ErroresDeGuardado.compartido.titulo == "No se ha podido guardar")
        #expect(mensaje.hasPrefix("El último cambio no se ha guardado y se ha deshecho."))
        #expect(mensaje == ErroresDeGuardado.textoAlGuardar)
        #expect(!mensaje.contains("Código"))

        // Nada de lo que no se guardó queda a medias: ni en este contexto ni en el almacén.
        #expect(!contexto.hasChanges)
        #expect(try guardados(contexto) == antes)
        #expect(try guardados(ModelContext(contexto.container)) == antes)
    }

    @Test("Quien sabe decir qué no se ha guardado pone su texto, sin código")
    func mensajePropio() {
        ErroresDeGuardado.compartido.alGuardar(fallo, mensaje: "No se ha podido guardar la aportación. Vuelve a intentarlo.")
        #expect(ErroresDeGuardado.compartido.mensaje == "No se ha podido guardar la aportación. Vuelve a intentarlo.")
    }

    @Test("El dominio y el número del error no salen en la alerta: quedan en Diagnóstico")
    func codigoEnDiagnostico() throws {
        let propio = NSError(domain: "PruebaDeLaAlerta", code: 7)
        ErroresDeGuardado.compartido.alGuardar(propio)
        let entrada = try #require(
            Diagnostico.compartido.registro.entradas.last { $0.errores.first?.dominio == "PruebaDeLaAlerta" })
        #expect(entrada.operacion == .guardar)
        #expect(entrada.errores.first?.codigo == 7)
        #expect(ErroresDeGuardado.compartido.mensaje?.contains("PruebaDeLaAlerta") == false)
    }

    @Test("Una lectura que falla lo dice: una lista vacía sin aviso sería «0 €»")
    func lecturaQueFalla() throws {
        let contexto = try preparar()
        let leidos = contexto.leer(FetchDescriptor<MovimientoGuardado>()) { _, _ in throw fallo }
        #expect(leidos.isEmpty)
        #expect(ErroresDeGuardado.compartido.titulo == "No se han podido leer tus datos")
        #expect(ErroresDeGuardado.compartido.mensaje?.contains("Código") == false)

        // La lectura normal da lo que hay y no toca el aviso anterior.
        ErroresDeGuardado.compartido.mensaje = nil
        #expect(contexto.leer(FetchDescriptor<MovimientoGuardado>()).count == 2)
        #expect(contexto.contar(FetchDescriptor<MovimientoGuardado>()) == 2)
        #expect(ErroresDeGuardado.compartido.mensaje == nil)
    }
}
