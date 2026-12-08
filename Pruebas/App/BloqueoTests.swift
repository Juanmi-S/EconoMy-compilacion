import EconoMyCore
import Foundation
import LocalAuthentication
import Testing
@testable import EconoMy

/// Un autenticador de mentira que responde por orden lo que se le dice (y repite lo último) y
/// cuenta cuántas veces se le ha preguntado.
actor AutenticadorContado: Autenticador {
    private var respuestas: [Bool]
    private(set) var preguntas = 0

    init(_ respuestas: [Bool]) {
        self.respuestas = respuestas.isEmpty ? [true] : respuestas
    }

    func autenticar(motivo: String) async -> Bool {
        preguntas += 1
        return respuestas.count > 1 ? respuestas.removeFirst() : respuestas[0]
    }
}

/// Un reloj que solo avanza cuando la prueba lo dice.
@MainActor
final class RelojDePrueba {
    private(set) var ahora = ContinuousClock.now

    func avanzar(_ segundos: Int) {
        ahora = ahora.advanced(by: .seconds(segundos))
    }
}

/// Paso 5.1 (B4): el bloqueo de la app. Aquí, sin ventana: cuándo pide Face ID, cuándo tapa y
/// qué hace con un archivo que llega estando bloqueada.
@MainActor
@Suite("El bloqueo de la app")
struct BloqueoTests {
    private let archivo = URL(fileURLWithPath: "/tmp/ticket.pdf")

    private func bloqueo(_ respuestas: [Bool], activado: Bool = true) -> (Bloqueo, AutenticadorContado, RelojDePrueba) {
        let autenticador = AutenticadorContado(respuestas)
        let reloj = RelojDePrueba()
        let bloqueo = Bloqueo(activado: activado, autenticador: autenticador, reloj: { reloj.ahora })
        return (bloqueo, autenticador, reloj)
    }

    /// Espera a que el autenticador haya contestado `preguntas` veces y la respuesta haya llegado.
    private func esperar(_ autenticador: AutenticadorContado, preguntas: Int) async throws {
        for _ in 0..<300 {
            if await autenticador.preguntas >= preguntas { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        // La respuesta se aplica en el hilo principal justo después.
        try await Task.sleep(for: .milliseconds(50))
    }

    /// Una app ya desbloqueada al arrancar.
    private func abierta(_ respuestas: [Bool] = [true]) async throws -> (Bloqueo, AutenticadorContado, RelojDePrueba) {
        let (bloqueo, autenticador, reloj) = bloqueo(respuestas)
        bloqueo.arrancar()
        try await esperar(autenticador, preguntas: 1)
        #expect(!bloqueo.estado.bloqueada)
        return (bloqueo, autenticador, reloj)
    }

    @Test("Arranca bloqueada, pide Face ID una vez y se abre al identificarse")
    func alArrancar() async throws {
        let (bloqueo, autenticador, _) = bloqueo([true])
        #expect(bloqueo.estado.bloqueada)
        #expect(bloqueo.tapa)
        bloqueo.arrancar()
        bloqueo.arrancar()
        try await esperar(autenticador, preguntas: 1)
        #expect(!bloqueo.estado.bloqueada)
        #expect(!bloqueo.tapa)
        #expect(await autenticador.preguntas == 1)
    }

    @Test("Con el bloqueo apagado arranca abierta y no pregunta nada")
    func apagado() async throws {
        let (bloqueo, autenticador, reloj) = bloqueo([true], activado: false)
        bloqueo.arrancar()
        bloqueo.pasaAlFondo()
        reloj.avanzar(3600)
        bloqueo.vuelveDelFondo()
        bloqueo.seActiva()
        try await Task.sleep(for: .milliseconds(50))
        #expect(!bloqueo.estado.bloqueada)
        #expect(await autenticador.preguntas == 0)
    }

    @Test("Volver a los 59 segundos no bloquea; a los 61, bloquea y pide Face ID")
    func margen() async throws {
        let (bloqueo, autenticador, reloj) = try await abierta([true, false])

        bloqueo.seDesactiva()
        bloqueo.pasaAlFondo()
        reloj.avanzar(59)
        bloqueo.vuelveDelFondo()
        bloqueo.seActiva()
        #expect(!bloqueo.estado.bloqueada)
        #expect(!bloqueo.tapa)

        bloqueo.seDesactiva()
        bloqueo.pasaAlFondo()
        reloj.avanzar(61)
        bloqueo.vuelveDelFondo()
        // Bloqueada ya antes de volver a estar activa: nada de lo de debajo llega a verse.
        #expect(bloqueo.estado.bloqueada)
        bloqueo.seActiva()
        try await esperar(autenticador, preguntas: 2)
        #expect(bloqueo.estado.bloqueada)
        #expect(await autenticador.preguntas == 2)
    }

    @Test("En cuanto la app deja de estar activa, se tapa; al volver, se destapa")
    func velo() async throws {
        let (bloqueo, _, _) = try await abierta()
        bloqueo.seDesactiva()
        #expect(bloqueo.velada)
        #expect(bloqueo.tapa)
        bloqueo.seActiva()
        #expect(!bloqueo.velada)
        #expect(!bloqueo.tapa)
    }

    @Test("Si Face ID falla, sigue bloqueada y no insiste sola: hay que tocar el botón")
    func faceIDFallido() async throws {
        let (bloqueo, autenticador, _) = bloqueo([false, true])
        bloqueo.arrancar()
        try await esperar(autenticador, preguntas: 1)
        #expect(bloqueo.estado.bloqueada)

        // El aviso de Face ID desactiva la app y al cerrarse la vuelve a activar: eso no es volver.
        bloqueo.seDesactiva()
        bloqueo.seActiva()
        try await Task.sleep(for: .milliseconds(50))
        #expect(await autenticador.preguntas == 1)
        #expect(bloqueo.tapa)

        bloqueo.pedirIdentificacion()
        try await esperar(autenticador, preguntas: 2)
        #expect(!bloqueo.estado.bloqueada)
    }

    @Test("Un archivo que llega con la app bloqueada espera a que te identifiques")
    func archivoBloqueada() async throws {
        let (bloqueo, autenticador, _) = bloqueo([true])
        bloqueo.recibir(archivo)
        #expect(bloqueo.urlPorAbrir == nil)
        bloqueo.arrancar()
        try await esperar(autenticador, preguntas: 1)
        #expect(bloqueo.urlPorAbrir == archivo)
    }

    @Test("Un archivo que llega con la app abierta se abre ya; si llega al volver tarde, espera")
    func archivoAlVolver() async throws {
        let (bloqueo, autenticador, reloj) = try await abierta([true, true])
        bloqueo.recibir(archivo)
        #expect(bloqueo.urlPorAbrir == archivo)
        bloqueo.urlPorAbrir = nil

        bloqueo.pasaAlFondo()
        reloj.avanzar(61)
        bloqueo.vuelveDelFondo()
        bloqueo.recibir(archivo)
        #expect(bloqueo.urlPorAbrir == nil)
        #expect(bloqueo.estado.bloqueada)
        bloqueo.seActiva()
        try await esperar(autenticador, preguntas: 2)
        #expect(!bloqueo.estado.bloqueada)
        #expect(bloqueo.urlPorAbrir == archivo)
    }

    @Test("Apagar el bloqueo pide identificarse; si falla, sigue encendido")
    func apagarPideFaceID() async throws {
        let (bloqueo, autenticador, _) = try await abierta([true, false, true])
        let primero = await bloqueo.apagar()
        #expect(!primero)
        #expect(bloqueo.estado.activado)
        let segundo = await bloqueo.apagar()
        #expect(segundo)
        #expect(!bloqueo.estado.activado)
        #expect(await autenticador.preguntas == 3)
    }

    @Test("Al terminar la configuración inicial el bloqueo queda encendido sin bloquear en el momento")
    func trasLaConfiguracion() async throws {
        let (bloqueo, autenticador, reloj) = bloqueo([true], activado: false)
        bloqueo.arrancar()
        bloqueo.activar(true)
        #expect(!bloqueo.estado.bloqueada)
        bloqueo.pasaAlFondo()
        reloj.avanzar(61)
        bloqueo.vuelveDelFondo()
        #expect(bloqueo.estado.bloqueada)
        bloqueo.seActiva()
        try await esperar(autenticador, preguntas: 1)
        #expect(!bloqueo.estado.bloqueada)
    }

    @Test("Sin Face ID ni código, la app solo se abre si el iPhone no tiene código")
    func sinCodigo() {
        func error(_ codigo: LAError.Code) -> NSError {
            NSError(domain: LAError.errorDomain, code: codigo.rawValue)
        }
        #expect(AutenticadorDelSistema.abreSinIdentificarse(error(.passcodeNotSet)))
        #expect(!AutenticadorDelSistema.abreSinIdentificarse(error(.biometryNotAvailable)))
        #expect(!AutenticadorDelSistema.abreSinIdentificarse(error(.biometryLockout)))
        #expect(!AutenticadorDelSistema.abreSinIdentificarse(error(.invalidContext)))
        #expect(!AutenticadorDelSistema.abreSinIdentificarse(nil))
        #expect(!AutenticadorDelSistema.abreSinIdentificarse(NSError(domain: "Otro", code: LAError.Code.passcodeNotSet.rawValue)))
    }
}
