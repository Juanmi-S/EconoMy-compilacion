import Foundation
import Testing
import UIKit
import UserNotifications
@testable import EconoMy

/// Auditoría de seguridad (2026-12-07): exportar sin cifrar pide identificarse, los avisos no
/// salen como banner con la app tapada, el manifiesto declara las fechas de archivos, la
/// escena que se reconecta no deja la app sin bloqueo, y dos limpiezas de pulido.
@MainActor
@Suite("Seguridad: hallazgos de la auditoría")
struct SeguridadDeAuditoriaTests {
    // MARK: S-2

    @Test("Con el bloqueo puesto, exportar los datos pide identificarse y sin identificarse no se exporta")
    func exportarPideIdentificarse() async {
        let rechaza = AutenticadorContado([false, true])
        #expect(await ExportacionDelAlmacen.identificar(bloqueoActivado: true, con: rechaza) == false)
        // Se puede volver a intentar.
        #expect(await ExportacionDelAlmacen.identificar(bloqueoActivado: true, con: rechaza) == true)
        #expect(await rechaza.preguntas == 2)
    }

    @Test("Sin bloqueo, exportar no pregunta nada")
    func exportarSinBloqueo() async {
        let autenticador = AutenticadorContado([false])
        #expect(await ExportacionDelAlmacen.identificar(bloqueoActivado: false, con: autenticador))
        #expect(await autenticador.preguntas == 0)
    }

    // MARK: S-3

    @Test("Con la app tapada, un aviso solo va al Centro de notificaciones")
    func avisosConLaAppTapada() {
        let tapada = PresentacionDeAvisos.opciones(appTapada: true)
        #expect(!tapada.contains(.banner))
        #expect(!tapada.contains(.sound))
        #expect(tapada.contains(.list))
        #expect(PresentacionDeAvisos.opciones(appTapada: false) == DelegadoDeAvisos.conLaAppAbierta)
    }

    @Test("Lo que se enseña sigue a lo que dice el bloqueo")
    func avisosSiguenAlBloqueo() {
        PresentacionDeAvisos.appTapada(true)
        #expect(!PresentacionDeAvisos.opcionesAhora().contains(.banner))
        PresentacionDeAvisos.appTapada(false)
        #expect(PresentacionDeAvisos.opcionesAhora().contains(.banner))
        PresentacionDeAvisos.appTapada(true)
    }

    // MARK: S-4

    @Test("El manifiesto de privacidad declara las fechas de archivos del propio contenedor")
    func manifiestoDeFechas() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let datos = try Data(contentsOf: url)
        let plist = try #require(try PropertyListSerialization.propertyList(from: datos, format: nil) as? [String: Any])
        let tipos = try #require(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let fechas = tipos.first { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryFileTimestamp" }
        let motivos = fechas?["NSPrivacyAccessedAPITypeReasons"] as? [String]
        #expect(motivos == ["C617.1"])
        // Lo que ya había sigue.
        #expect(tipos.contains { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults" })
    }

    // MARK: S-13

    @Test("Si la escena se desconecta, la app queda tapada y, pasado el margen, bloqueada")
    func escenaDesconectada() async throws {
        let reloj = RelojDePrueba()
        let bloqueo = Bloqueo(activado: true, autenticador: AutenticadorContado([true]), reloj: { reloj.ahora })
        bloqueo.arrancar()
        try await Task.sleep(for: .milliseconds(100))
        #expect(!bloqueo.estado.bloqueada)

        bloqueo.escenaDesconectada()
        #expect(!bloqueo.conVentana)
        #expect(bloqueo.tapa)

        reloj.avanzar(61)
        bloqueo.vuelveDelFondo()
        #expect(bloqueo.estado.bloqueada)
    }

    // MARK: S-10

    @Test("Una imagen con más píxeles que el tope no se decodifica")
    func dimensionesDeLaImagen() throws {
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        let png = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100), format: formato).pngData { contexto in
            UIColor.white.setFill()
            contexto.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        }
        #expect(ImportadorDeTickets.dimensionesAceptables(png, limite: 10_000))
        #expect(!ImportadorDeTickets.dimensionesAceptables(png, limite: 9_999))
        #expect(ImportadorDeTickets.dimensionesAceptables(png))
        // Lo que no es una imagen sigue su camino de siempre.
        #expect(ImportadorDeTickets.dimensionesAceptables(Data("no es una imagen".utf8)))
    }

    // MARK: S-11

    @Test("Las copias antiguas sin cifrar se borran al arrancar, no solo al abrir «Copia de seguridad»")
    func copiasAntiguasAlArrancar() async throws {
        let documentos = URL.temporaryDirectory.appending(path: "docs-\(UUID().uuidString)", directoryHint: .isDirectory)
        let antiguas = documentos.appending(path: "CopiasAutomaticas", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: antiguas, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: antiguas.appending(path: "vieja.json"))
        defer { try? FileManager.default.removeItem(at: documentos) }

        // En memoria (capturas y pruebas) no toca nada.
        CopiaAutomatica.borrarLasAntiguasEnSegundoPlano(modo: .pruebas, en: documentos)
        try await Task.sleep(for: .milliseconds(100))
        #expect(FileManager.default.fileExists(atPath: antiguas.path))

        CopiaAutomatica.borrarLasAntiguasEnSegundoPlano(modo: .normal, en: documentos)
        for _ in 0..<100 where FileManager.default.fileExists(atPath: antiguas.path) {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!FileManager.default.fileExists(atPath: antiguas.path))
    }
}
