import EconoMyCore
import Foundation
import SwiftData
import Synchronization
import Testing
@testable import EconoMy

/// Un sistema de archivos de mentira que apunta la protección que se le pide para cada
/// archivo. El simulador no aplica la protección, así que lo que se comprueba es lo que la
/// app pide; que iOS lo cumpla se mira en el iPhone.
final class ProteccionApuntada: Sendable {
    private let puestas = Mutex<[String: FileProtectionType]>([:])
    private let peticiones = Mutex<[String]>([])
    /// Las clases que este sistema se niega a poner, como hace iOS con el iPhone bloqueado.
    let rechazadas: Set<FileProtectionType>

    init(rechazadas: Set<FileProtectionType> = []) {
        self.rechazadas = rechazadas
    }

    /// Los archivos se nombran por su ruta sin enlaces, para que dé igual cómo se llegó a ellos.
    static func nombre(_ url: URL) -> String {
        url.resolvingSymlinksInPath().path
    }

    var sistema: ProteccionEnReposo.Sistema {
        ProteccionEnReposo.Sistema(
            leer: { url in self.puestas.withLock { $0[Self.nombre(url)] } },
            poner: { clase, url in
                self.peticiones.withLock { $0.append(Self.nombre(url)) }
                if self.rechazadas.contains(clase) { throw CocoaError(.fileWriteNoPermission) }
                self.puestas.withLock { $0[Self.nombre(url)] = clase }
            })
    }

    func clase(de url: URL) -> FileProtectionType? {
        puestas.withLock { $0[Self.nombre(url)] }
    }

    /// Cuántas veces se ha pedido cambiar algo.
    var cambiosPedidos: Int {
        peticiones.withLock { $0.count }
    }
}

/// Paso 5.3: la protección de los datos con el iPhone bloqueado se pide archivo por archivo,
/// y lo que la app dice de la privacidad es verdad.
@Suite("Protección en reposo y textos de privacidad")
struct ProteccionEnReposoTests {
    private let trasElPrimerDesbloqueo = FileProtectionType.completeUntilFirstUserAuthentication

    /// Los archivos de una app con un poco de todo, en una carpeta temporal.
    private struct Archivos {
        let raiz: URL
        let almacen: URL
        let copiaDelEsquema: URL
        let diagnostico: URL
        let red: URL

        var reglas: [ProteccionEnReposo.Regla] {
            ProteccionEnReposo.reglas(
                almacen: almacen, copiaDelEsquema: copiaDelEsquema, diagnostico: diagnostico, red: red)
        }

        var originales: URL { ProteccionEnReposo.carpetaDeOriginales(almacen: almacen) }

        func escribir(_ url: URL) throws {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("prueba".utf8).write(to: url)
        }
    }

    private func arbolDePrueba() throws -> Archivos {
        let raiz = FileManager.default.temporaryDirectory
            .appending(path: "proteccion-\(UUID().uuidString)", directoryHint: .isDirectory)
        let soporte = raiz.appending(path: "Soporte", directoryHint: .isDirectory)
        let archivos = Archivos(
            raiz: raiz,
            almacen: soporte.appending(path: "datos.store"),
            copiaDelEsquema: soporte.appending(path: "AntesDeMigrar", directoryHint: .isDirectory),
            diagnostico: soporte.appending(path: "Diagnostico", directoryHint: .isDirectory).appending(path: "registro.json"),
            red: soporte.appending(path: "AntesDeRestaurar", directoryHint: .isDirectory))
        for sufijo in ["", "-wal", "-shm"] {
            try archivos.escribir(URL(fileURLWithPath: archivos.almacen.path + sufijo))
        }
        try archivos.escribir(archivos.originales.appending(path: "ticket-1"))
        try archivos.escribir(archivos.originales.appending(path: "ticket-2"))
        try archivos.escribir(archivos.copiaDelEsquema.appending(path: "datos.store"))
        try archivos.escribir(archivos.diagnostico)
        try archivos.escribir(archivos.red.appending(path: "copia"))
        try archivos.escribir(archivos.red.appending(path: "originales").appending(path: "uno"))
        try archivos.escribir(soporte.appending(path: "otra-cosa.txt"))
        return archivos
    }

    // MARK: Qué se pide

    @Test("La base de datos se puede leer tras el primer desbloqueo: el Atajo apunta con el iPhone bloqueado")
    func almacen() throws {
        let archivos = try arbolDePrueba()
        defer { try? FileManager.default.removeItem(at: archivos.raiz) }
        let apuntada = ProteccionApuntada()
        let resultado = ProteccionEnReposo.aplicar(archivos.reglas, sistema: apuntada.sistema, registro: Diagnostico(archivo: nil))

        #expect(resultado.fallidos.isEmpty)
        for sufijo in ["", "-wal", "-shm"] {
            let archivo = URL(fileURLWithPath: archivos.almacen.path + sufijo)
            #expect(apuntada.clase(de: archivo) == trasElPrimerDesbloqueo, "datos.store\(sufijo)")
        }
        // La carpeta también: los -wal y -shm que SQLite cree después la heredan.
        #expect(apuntada.clase(de: archivos.almacen.deletingLastPathComponent()) == trasElPrimerDesbloqueo)
        #expect(apuntada.clase(de: archivos.copiaDelEsquema) == trasElPrimerDesbloqueo)
        #expect(apuntada.clase(de: archivos.copiaDelEsquema.appending(path: "datos.store")) == trasElPrimerDesbloqueo)
        #expect(apuntada.clase(de: archivos.diagnostico) == trasElPrimerDesbloqueo)
        #expect(apuntada.clase(de: archivos.diagnostico.deletingLastPathComponent()) == trasElPrimerDesbloqueo)
    }

    @Test("Los originales de los tickets y la red de «Restaurar» piden protección completa")
    func completa() throws {
        let archivos = try arbolDePrueba()
        defer { try? FileManager.default.removeItem(at: archivos.raiz) }
        let apuntada = ProteccionApuntada()
        ProteccionEnReposo.aplicar(archivos.reglas, sistema: apuntada.sistema, registro: Diagnostico(archivo: nil))

        #expect(apuntada.clase(de: archivos.originales) == .complete)
        #expect(apuntada.clase(de: archivos.originales.appending(path: "ticket-1")) == .complete)
        #expect(apuntada.clase(de: archivos.originales.appending(path: "ticket-2")) == .complete)
        #expect(apuntada.clase(de: archivos.red) == .complete)
        #expect(apuntada.clase(de: archivos.red.appending(path: "copia")) == .complete)
        #expect(apuntada.clase(de: archivos.red.appending(path: "originales")) == .complete)
        #expect(apuntada.clase(de: archivos.red.appending(path: "originales").appending(path: "uno")) == .complete)
    }

    @Test("Lo que no es de la app no se toca, y lo que no existe no da error")
    func loDemas() throws {
        let archivos = try arbolDePrueba()
        defer { try? FileManager.default.removeItem(at: archivos.raiz) }
        try FileManager.default.removeItem(at: archivos.red)
        try FileManager.default.removeItem(at: archivos.originales)
        let apuntada = ProteccionApuntada()
        let resultado = ProteccionEnReposo.aplicar(archivos.reglas, sistema: apuntada.sistema, registro: Diagnostico(archivo: nil))

        #expect(resultado.fallidos.isEmpty)
        #expect(apuntada.clase(de: archivos.almacen.deletingLastPathComponent().appending(path: "otra-cosa.txt")) == nil)
        #expect(apuntada.clase(de: archivos.red) == nil)
        // La carpeta que la app aún no ha preparado tampoco se crea.
        #expect(!FileManager.default.fileExists(atPath: archivos.red.path))
    }

    @Test("La red que se está preparando durante una restauración también va con protección completa")
    func redEnPreparacion() throws {
        let archivos = try arbolDePrueba()
        defer { try? FileManager.default.removeItem(at: archivos.raiz) }
        let nueva = CopiaAutomatica.enPreparacion(archivos.red)
        try archivos.escribir(nueva.appending(path: "copia"))
        let apuntada = ProteccionApuntada()
        ProteccionEnReposo.aplicar(archivos.reglas, sistema: apuntada.sistema, registro: Diagnostico(archivo: nil))
        #expect(apuntada.clase(de: nueva.appending(path: "copia")) == .complete)
    }

    @Test("Ninguna regla deja un archivo sin protección")
    func ningunaSinProteccion() throws {
        let archivos = try arbolDePrueba()
        defer { try? FileManager.default.removeItem(at: archivos.raiz) }
        let admitidas: Set<FileProtectionType> = [.complete, trasElPrimerDesbloqueo]
        for regla in archivos.reglas + ProteccionEnReposo.reglas() {
            #expect(admitidas.contains(regla.clase), "\(regla.url.lastPathComponent)")
        }
    }

    @Test("Las reglas de la app hablan de sus archivos de verdad")
    func reglasDeLaApp() {
        let reglas = ProteccionEnReposo.reglas()
        func clase(_ url: URL) -> FileProtectionType? {
            reglas.first { ProteccionApuntada.nombre($0.url) == ProteccionApuntada.nombre(url) }?.clase
        }
        #expect(clase(Almacen.archivo) == trasElPrimerDesbloqueo)
        #expect(clase(URL(fileURLWithPath: Almacen.archivo.path + "-wal")) == trasElPrimerDesbloqueo)
        #expect(clase(URL(fileURLWithPath: Almacen.archivo.path + "-shm")) == trasElPrimerDesbloqueo)
        #expect(clase(Almacen.carpetaDeCopiasDelEsquema) == trasElPrimerDesbloqueo)
        #expect(clase(Diagnostico.archivoPorDefecto.deletingLastPathComponent()) == trasElPrimerDesbloqueo)
        #expect(clase(CopiaAutomatica.carpeta) == .complete)
        #expect(clase(CopiaAutomatica.enPreparacion(CopiaAutomatica.carpeta)) == .complete)
        #expect(clase(ProteccionEnReposo.carpetaDeOriginales(almacen: Almacen.archivo)) == .complete)
    }

    // MARK: Cómo se pide

    @Test("La segunda vez no se pide nada: todo tiene ya su protección")
    func soloLoQueCambia() throws {
        let archivos = try arbolDePrueba()
        defer { try? FileManager.default.removeItem(at: archivos.raiz) }
        let apuntada = ProteccionApuntada()
        let registro = Diagnostico(archivo: nil)
        let primera = ProteccionEnReposo.aplicar(archivos.reglas, sistema: apuntada.sistema, registro: registro)
        let pedidos = apuntada.cambiosPedidos
        #expect(primera.cambiados.count == pedidos)
        #expect(pedidos == ProteccionEnReposo.pedidas(archivos.reglas).count)

        let segunda = ProteccionEnReposo.aplicar(archivos.reglas, sistema: apuntada.sistema, registro: registro)
        #expect(segunda.cambiados.isEmpty)
        #expect(apuntada.cambiosPedidos == pedidos)

        // Un ticket nuevo: solo se pide lo suyo.
        try archivos.escribir(archivos.originales.appending(path: "ticket-3"))
        let tercera = ProteccionEnReposo.aplicar(archivos.reglas, sistema: apuntada.sistema, registro: registro)
        #expect(tercera.cambiados.map(\.lastPathComponent) == ["ticket-3"])
        #expect(apuntada.clase(de: archivos.originales.appending(path: "ticket-3")) == .complete)
    }

    @Test("Con el iPhone bloqueado no se puede subir la protección: se apunta cuántos faltan, sin rutas, y se reintenta")
    func bloqueado() throws {
        let archivos = try arbolDePrueba()
        defer { try? FileManager.default.removeItem(at: archivos.raiz) }
        let registro = Diagnostico(archivo: nil)
        let bloqueado = ProteccionApuntada(rechazadas: [.complete])
        let resultado = ProteccionEnReposo.aplicar(archivos.reglas, sistema: bloqueado.sistema, registro: registro)

        // Los dos tickets, su carpeta, y la red con su copia, su carpeta de originales y uno dentro.
        #expect(resultado.fallidos.count == 7)
        #expect(bloqueado.clase(de: archivos.almacen) == trasElPrimerDesbloqueo)
        let entrada = try #require(registro.registro.errores.first)
        #expect(entrada.operacion == .proteger)
        #expect(entrada.errores.first == CodigoDeError(dominio: "EconoMy.ProteccionEnReposo", codigo: 7))
        #expect(registro.registro.errores.count == 1)
        let texto = registro.texto(generado: .now)
        #expect(!texto.contains("ticket-1"))
        #expect(!texto.contains(archivos.raiz.lastPathComponent))

        // Ya desbloqueado, la siguiente vez se protege lo que faltaba.
        let desbloqueado = ProteccionApuntada()
        let despues = ProteccionEnReposo.aplicar(archivos.reglas, sistema: desbloqueado.sistema, registro: registro)
        #expect(despues.fallidos.isEmpty)
        #expect(desbloqueado.clase(de: archivos.originales.appending(path: "ticket-1")) == .complete)
        #expect(registro.registro.errores.count == 1)
    }

    @Test("Pedírselo al sistema de verdad no da error")
    func sistemaReal() throws {
        let archivos = try arbolDePrueba()
        defer { try? FileManager.default.removeItem(at: archivos.raiz) }
        let resultado = ProteccionEnReposo.aplicar(archivos.reglas, registro: Diagnostico(archivo: nil))
        #expect(resultado.fallidos.isEmpty)
    }

    @Test("En las capturas y las pruebas no hay archivos que proteger")
    func enMemoria() {
        // No lanza ninguna tarea ni toca los archivos de la app.
        ProteccionEnReposo.aplicarEnSegundoPlano(modo: .anfitrion)
        ProteccionEnReposo.aplicarEnSegundoPlano(modo: .pruebas)
    }

    // MARK: Dónde guarda SwiftData los originales

    @Test("El PDF de un ticket se guarda en la carpeta que se protege entera")
    @MainActor
    func carpetaDeOriginales() throws {
        let raiz = FileManager.default.temporaryDirectory
            .appending(path: "originales-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: raiz, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: raiz) }
        let almacen = raiz.appending(path: "datos.store")
        let carpeta = ProteccionEnReposo.carpetaDeOriginales(almacen: almacen)
        #expect(carpeta.lastPathComponent == "_EXTERNAL_DATA")
        #expect(carpeta.deletingLastPathComponent().lastPathComponent == ".datos_SUPPORT")

        do {
            let contexto = ModelContext(try Almacen.abrir(en: almacen))
            let ticket = Ticket(comercio: "Super La Plaza", fecha: nil, total: 12, lineas: [])
            // Dos megas: SwiftData lo deja fuera de la base de datos.
            let pdf = Data(repeating: 0x25, count: 2_000_000)
            contexto.insert(TicketGuardado(ticket, movimientoID: nil, archivo: pdf, tipoArchivo: "pdf"))
            try contexto.save()
        }

        let guardados = (try? FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        let tamanos = guardados.compactMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }
        #expect(tamanos.contains { $0 >= 2_000_000 }, "El original no está en \(carpeta.lastPathComponent)")

        // Y entra en lo que la app pide proteger del todo.
        let reglas = ProteccionEnReposo.reglas(
            almacen: almacen, copiaDelEsquema: raiz.appending(path: "AntesDeMigrar"),
            diagnostico: raiz.appending(path: "Diagnostico").appending(path: "registro.json"),
            red: raiz.appending(path: "AntesDeRestaurar"))
        let apuntada = ProteccionApuntada()
        ProteccionEnReposo.aplicar(reglas, sistema: apuntada.sistema, registro: Diagnostico(archivo: nil))
        for original in guardados {
            #expect(apuntada.clase(de: original) == .complete)
        }
        #expect(apuntada.clase(de: almacen) == trasElPrimerDesbloqueo)
    }

    // MARK: Lo que la app dice

    @Test("La bienvenida ya no dice que los datos no salen del iPhone: dice dónde están")
    func textoDeLaBienvenida() {
        let texto = TextosDePrivacidad.bienvenida
        #expect(!texto.localizedCaseInsensitiveContains("no salen"))
        #expect(texto.contains("este iPhone"))
        #expect(texto.contains("copia de seguridad de iCloud"))
        #expect(texto.contains("no tiene servidores"))
    }

    @Test("Los textos de la copia cuentan con la copia de iCloud del iPhone")
    func textosDeLaCopia() {
        for texto in [TextosDePrivacidad.consejoDeCopia, TextosDePrivacidad.avisoDeCopia, TextosDePrivacidad.paraQueSirveLaCopia] {
            #expect(texto.contains("copia de iCloud"))
            #expect(!texto.contains("Sin iCloud"))
            #expect(!texto.contains("no use iCloud"))
        }
    }
}
