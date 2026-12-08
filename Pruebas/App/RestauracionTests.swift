import CryptoKit
import EconoMyCore
import Foundation
import Security
import SwiftData
import Synchronization
import Testing
@testable import EconoMy

extension Copias.Red {
    /// Una red en una carpeta temporal y con una clave nueva: las pruebas no tocan ni el
    /// llavero ni la red de la app.
    static func dePrueba() -> Copias.Red {
        let carpeta = FileManager.default.temporaryDirectory
            .appending(path: "red-\(UUID().uuidString)", directoryHint: .isDirectory)
        let clave = SymmetricKey(size: .bits256)
        return Copias.Red(carpeta: carpeta, clave: { clave })
    }
}

/// Paso 5.2 (B5): restaurar una copia ya no es un salto sin red. La copia se comprueba antes de
/// tocar nada, un fallo a medias deja los datos como estaban y la última restauración se
/// puede deshacer.
@MainActor
@Suite("Restaurar una copia de seguridad")
struct RestauracionTests {
    private let fallo = NSError(domain: "PruebaDeRestauracion", code: 9)
    /// Ajustes propios de la prueba: restaurar y crear no tocan los `UserDefaults` del simulador.
    private let ajustes: UserDefaults

    init() throws {
        ajustes = try #require(UserDefaults(suiteName: "restauracion-\(UUID().uuidString)"))
    }

    private func dia(_ numero: Int) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: numero, hour: 12)) ?? .now
    }

    private let idDelTicketComun = UUID()
    private let idDelTicketQueSeVa = UUID()

    /// Los datos «de antes»: una cuenta, dos pagos, dos tickets con su original y una
    /// conversación con Emy.
    private func almacen() throws -> ModelContext {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let categorias = Array(Categoria.iniciales().prefix(3))
        let cuenta = Cuenta(nombre: "Banco Azul", entidad: "Banco Azul", saldoInicial: 1500, fechaSaldoInicial: dia(1))
        let compra = Movimiento(
            fecha: dia(2), importe: -30, comercio: "Super La Plaza", cuentaID: cuenta.id, categoriaID: categorias[2].id)
        let cafe = Movimiento(fecha: dia(3), importe: -2, comercio: "Bar Central", cuentaID: cuenta.id)
        contexto.insert(CuentaGuardada(cuenta, orden: 0))
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        contexto.insert(MovimientoGuardado(compra))
        contexto.insert(MovimientoGuardado(cafe))
        contexto.insert(TicketGuardado(
            Ticket(comercio: "Super La Plaza", fecha: dia(2), total: 30, lineas: []), movimientoID: compra.id,
            texto: "TEXTO DEL TICKET COMUN", archivo: Data("PDF-COMUN".utf8), tipoArchivo: "pdf",
            id: idDelTicketComun, creadoEn: dia(2)))
        contexto.insert(TicketGuardado(
            Ticket(comercio: "Bar Central", fecha: dia(3), total: 2, lineas: []), movimientoID: cafe.id,
            texto: "TEXTO DEL TICKET QUE SE VA", archivo: Data("FOTO-QUE-SE-VA".utf8), tipoArchivo: "jpg",
            id: idDelTicketQueSeVa, creadoEn: dia(3)))
        contexto.insert(MensajeEmyGuardado(id: UUID(), pregunta: "¿Cuánto llevo gastado?", respuesta: nil))
        contexto.insert(AliasEmyGuardado(alias: "el súper", destino: "Supermercado"))
        try contexto.save()
        return contexto
    }

    /// La copia que se restaura: otros datos, con uno de los tickets de antes y uno nuevo.
    private func copia() -> CopiaDeSeguridad {
        let categorias = Array(Categoria.iniciales().prefix(5))
        let cuenta = Cuenta(nombre: "Bróker Norte", entidad: "Bróker Norte", saldoInicial: 800, fechaSaldoInicial: dia(1))
        let pago = Movimiento(
            fecha: dia(4), importe: -45, comercio: "Librería", cuentaID: cuenta.id, categoriaID: categorias[4].id)
        return CopiaDeSeguridad(
            fecha: dia(5), cuentas: [cuenta], categorias: categorias, movimientos: [pago],
            tickets: [
                TicketAdjunto(
                    id: idDelTicketComun, movimientoID: pago.id,
                    ticket: Ticket(comercio: "Librería", fecha: dia(4), total: 45, lineas: []), creadoEn: dia(4)),
                TicketAdjunto(
                    movimientoID: nil, ticket: Ticket(comercio: "Papelería", fecha: dia(4), total: 7, lineas: []),
                    creadoEn: dia(4)),
            ])
    }

    /// Lo que hay en el almacén, puesto de forma que dos estados iguales den el mismo texto.
    private func foto(_ contexto: ModelContext) throws -> [String] {
        foto(try Copias.crear(contexto: ModelContext(contexto.container), ajustes: ajustes))
    }

    private func foto(_ copia: CopiaDeSeguridad) -> [String] {
        var lineas = copia.cuentas.map { "cuenta \($0.id) \($0.nombre) \($0.saldoInicial)" }
        lineas += copia.categorias.map { "categoría \($0.id) \($0.nombre)" }.sorted()
        lineas += copia.movimientos.map { "pago \($0.id) \($0.comercio) \($0.importe) \($0.fecha.timeIntervalSince1970)" }.sorted()
        lineas += copia.tickets.map { "ticket \($0.id) \($0.ticket.comercio) \($0.ticket.total)" }.sorted()
        return lineas
    }

    private func ticket(_ id: UUID, en contexto: ModelContext) throws -> TicketGuardado? {
        try contexto.fetch(FetchDescriptor<TicketGuardado>()).first { $0.id == id }
    }

    private func conversacion(_ contexto: ModelContext) throws -> Int {
        try contexto.fetchCount(FetchDescriptor<MensajeEmyGuardado>())
            + contexto.fetchCount(FetchDescriptor<AliasEmyGuardado>())
    }

    // MARK: Restaurar

    @Test("Restaurar deja exactamente los datos de la copia, guardados")
    func restaurar() throws {
        let contexto = try almacen()
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }
        let copia = copia()

        try Copias.restaurar(copia, en: contexto, red: red, ajustes: ajustes)

        #expect(try foto(contexto) == foto(copia))
        #expect(!contexto.hasChanges)
        // La conversación con Emy hablaba de los datos anteriores.
        #expect(try conversacion(contexto) == 0)
    }

    @Test("Un ticket que sigue en la copia conserva su PDF; el que no está en la copia se va")
    func originales() throws {
        let contexto = try almacen()
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }

        try Copias.restaurar(copia(), en: contexto, red: red, ajustes: ajustes)

        let comun = try #require(try ticket(idDelTicketComun, en: contexto))
        #expect(comun.comercio == "Librería")
        #expect(comun.archivo == Data("PDF-COMUN".utf8))
        #expect(comun.tipoArchivo == "pdf")
        #expect(comun.textoOriginal == "TEXTO DEL TICKET COMUN")
        #expect(try ticket(idDelTicketQueSeVa, en: contexto) == nil)
        #expect(try contexto.fetchCount(FetchDescriptor<TicketGuardado>()) == 2)
    }

    @Test("Si la restauración falla a medias, los datos se quedan como estaban y la red no cambia")
    func falloAMedias() throws {
        let contexto = try almacen()
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }
        let antes = try foto(contexto)
        let provocado = self.fallo

        #expect(throws: (any Error).self) {
            try Copias.restaurar(copia(), en: contexto, red: red, ajustes: ajustes, guardado: { _ in throw provocado })
        }

        #expect(try foto(contexto) == antes)
        #expect(!contexto.hasChanges)
        #expect(try conversacion(contexto) == 2)
        #expect(try ticket(idDelTicketQueSeVa, en: contexto)?.archivo == Data("FOTO-QUE-SE-VA".utf8))
        #expect(try ticket(idDelTicketComun, en: contexto)?.comercio == "Super La Plaza")
        #expect(Copias.ultimaRestauracion(red: red) == nil)
        #expect(!FileManager.default.fileExists(atPath: CopiaAutomatica.enPreparacion(red.carpeta).path))
    }

    @Test("Una copia con datos imposibles se rechaza antes de tocar nada")
    func copiaNoValida() throws {
        let contexto = try almacen()
        let red = Copias.Red.dePrueba()
        let antes = try foto(contexto)
        var mala = copia()
        mala.movimientos[0].fecha = Date(timeIntervalSince1970: 400_000_000_000)

        #expect(throws: ProblemaDeCopia.fecha(.movimientos)) {
            try Copias.restaurar(mala, en: contexto, red: red, ajustes: ajustes)
        }

        #expect(try foto(contexto) == antes)
        #expect(try conversacion(contexto) == 2)
        #expect(Copias.ultimaRestauracion(red: red) == nil)
    }

    // MARK: Deshacer

    @Test("Deshacer devuelve los datos de antes, con el original del ticket que se había ido; y se puede volver")
    func deshacer() throws {
        let contexto = try almacen()
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }
        let antes = try foto(contexto)
        let copia = copia()

        try Copias.restaurar(copia, en: contexto, red: red, ajustes: ajustes)
        #expect(Copias.ultimaRestauracion(red: red) != nil)

        try Copias.deshacerRestauracion(en: contexto, red: red, ajustes: ajustes)
        #expect(try foto(contexto) == antes)
        let vuelto = try #require(try ticket(idDelTicketQueSeVa, en: contexto))
        #expect(vuelto.archivo == Data("FOTO-QUE-SE-VA".utf8))
        #expect(vuelto.tipoArchivo == "jpg")
        #expect(vuelto.textoOriginal == "TEXTO DEL TICKET QUE SE VA")
        #expect(try ticket(idDelTicketComun, en: contexto)?.archivo == Data("PDF-COMUN".utf8))

        // Deshacer también se puede deshacer: vuelven los datos de la copia.
        try Copias.deshacerRestauracion(en: contexto, red: red, ajustes: ajustes)
        #expect(try foto(contexto) == foto(copia))
    }

    @Test("Sin ninguna restauración hecha no hay nada que deshacer")
    func nadaQueDeshacer() throws {
        let contexto = try almacen()
        let red = Copias.Red.dePrueba()
        let antes = try foto(contexto)
        #expect(Copias.ultimaRestauracion(red: red) == nil)
        #expect(throws: (any Error).self) { try Copias.deshacerRestauracion(en: contexto, red: red, ajustes: ajustes) }
        #expect(try foto(contexto) == antes)
    }

    // MARK: La red

    @Test("La red va cifrada, es una sola y queda fuera de la copia del iPhone")
    func red() throws {
        let contexto = try almacen()
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }
        try Copias.restaurar(copia(), en: contexto, red: red, ajustes: ajustes)

        // Nada de lo guardado se lee a simple vista.
        let archivos = try #require(FileManager.default.enumerator(at: red.carpeta, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { !$0.hasDirectoryPath }
        #expect(archivos.count == 2) // la copia y el original del ticket que se fue
        for archivo in archivos {
            let contenido = String(decoding: try Data(contentsOf: archivo), as: UTF8.self)
            for legible in ["Banco Azul", "Super La Plaza", "FOTO-QUE-SE-VA", "TEXTO DEL TICKET"] {
                #expect(!contenido.contains(legible), "«\(legible)» se lee en \(archivo.lastPathComponent)")
            }
        }
        // Con otra clave no se abre.
        #expect(throws: (any Error).self) {
            try CopiaAutomatica.leer(de: red.carpeta, clave: SymmetricKey(size: .bits256))
        }
        let excluida = try red.carpeta.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
        #expect(excluida == true)

        // Otra restauración sustituye la red: solo queda la de la última vez.
        let antesDeLaSegunda = try foto(contexto)
        try Copias.restaurar(CopiaDeSeguridad(cuentas: [], categorias: [], movimientos: []), en: contexto, red: red, ajustes: ajustes)
        let guardada = try CopiaAutomatica.leer(de: red.carpeta, clave: try red.clave())
        #expect(foto(guardada) == antesDeLaSegunda)
        #expect(!FileManager.default.fileExists(atPath: CopiaAutomatica.enPreparacion(red.carpeta).path))
    }

    @Test("La clave de la red se crea una vez y el llavero devuelve siempre la misma")
    func llavero() throws {
        let primera: SymmetricKey
        do {
            primera = try LlaveroDeCopias.clave()
        } catch let fallo as LlaveroDeCopias.Fallo where fallo.estado == errSecMissingEntitlement {
            // La app de las pruebas va sin firmar y iOS no le deja usar el llavero (-34018).
            // Con la app firmada sí: queda pendiente de comprobar en el iPhone.
            return
        }
        let segunda = try LlaveroDeCopias.clave()
        #expect(primera.withUnsafeBytes { Data($0) } == segunda.withUnsafeBytes { Data($0) })
        #expect(primera.bitCount == 256)
    }

    @Test("Las copias automáticas antiguas, sin cifrar, se borran")
    func antiguas() throws {
        let documentos = FileManager.default.temporaryDirectory
            .appending(path: "documentos-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: documentos) }
        let carpeta = documentos.appending(path: "CopiasAutomaticas", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: carpeta.appending(path: "antes-de-restaurar-2026-12-01-101500.json"))

        CopiaAutomatica.borrarLasAntiguas(en: documentos)
        #expect(!FileManager.default.fileExists(atPath: carpeta.path))
    }

    // MARK: Leer el archivo

    @Test("Al elegir un archivo: una copia normal se abre comprobada y una protegida pide contraseña")
    func leerArchivo() async throws {
        let carpeta = FileManager.default.temporaryDirectory
            .appending(path: "copias-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let original = copia()
        let datos = try original.codificar()

        let normal = carpeta.appending(path: "normal.json")
        try datos.write(to: normal)
        guard case .abierta(let leida) = try await Copias.leer(normal) else {
            Issue.record("Una copia normal no se ha abierto")
            return
        }
        #expect(foto(leida) == foto(original))

        let protegida = carpeta.appending(path: "protegida.json")
        try CifradoDeCopias.proteger(datos, contrasena: "una contraseña larga").write(to: protegida)
        guard case .protegida(let cifrada) = try await Copias.leer(protegida) else {
            Issue.record("Una copia protegida no se ha reconocido")
            return
        }
        let abierta = try Copias.abrir(try CifradoDeCopias.abrir(cifrada, contrasena: "una contraseña larga"))
        #expect(foto(abierta) == foto(original))
    }

    @Test("Leer el archivo de una copia, y comprobarla, no ocupa el hilo de la pantalla")
    func leerArchivoFueraDelHiloPrincipal() async throws {
        let carpeta = FileManager.default.temporaryDirectory
            .appending(path: "copias-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let archivo = carpeta.appending(path: "copia.json")
        try copia().codificar().write(to: archivo)

        let enElPrincipal = Mutex<Bool?>(nil)
        _ = try await Copias.leer(archivo) { enElPrincipal.withLock { $0 = Thread.isMainThread } }
        #expect(enElPrincipal.withLock { $0 } == false)
    }

    @Test("Un archivo de copia mayor que el tope se rechaza sin leerlo")
    func archivoDeCopiaDemasiadoGrande() async throws {
        // El tope real es de 200 MB: un archivo disperso lo pasa sin ocupar disco.
        let carpeta = FileManager.default.temporaryDirectory
            .appending(path: "copias-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let archivo = carpeta.appending(path: "enorme.json")
        FileManager.default.createFile(atPath: archivo.path(), contents: nil)
        let manejador = try FileHandle(forWritingTo: archivo)
        try manejador.truncate(atOffset: UInt64(Copias.tamanoMaximo + 1))
        try manejador.close()
        do {
            _ = try await Copias.leer(archivo)
            Issue.record("Se ha leído un archivo mayor que el tope")
        } catch {
            #expect(error as? Copias.ErrorDeArchivo == .demasiadoGrande)
        }
    }

    @Test("Cada fallo al leer o abrir una copia se dice con palabras y sin cerrar la app")
    func motivos() async throws {
        let carpeta = FileManager.default.temporaryDirectory
            .appending(path: "copias-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }

        func motivo(_ operacion: () async throws -> Void) async -> String {
            do {
                try await operacion()
                return "sin error"
            } catch {
                return Copias.motivo(error)
            }
        }

        let basura = carpeta.appending(path: "basura.json")
        try Data("esto no es una copia".utf8).write(to: basura)
        #expect(await motivo { _ = try await Copias.leer(basura) } == "El archivo no es una copia válida de EconoMy.")

        var mala = copia()
        mala.cuentas[0].saldoInicial = Decimal(string: "1e30") ?? 0
        let imposible = carpeta.appending(path: "imposible.json")
        try mala.codificar().write(to: imposible)
        #expect(await motivo { _ = try await Copias.leer(imposible) }
            == "Esta copia no se puede restaurar. Tiene una cantidad imposible en las cuentas. No se ha cambiado nada.")

        var nueva = copia()
        nueva.versionFormato = CopiaDeSeguridad.versionActual + 1
        #expect(await motivo { _ = try Copias.abrir(try nueva.codificar()) }.hasPrefix("Esta copia es de una versión más nueva"))

        let cifrada = try CifradoDeCopias.proteger(try copia().codificar(), contrasena: "una contraseña larga")
        #expect(await motivo { _ = try CifradoDeCopias.abrir(cifrada, contrasena: "otra contraseña") } == "La contraseña no es la buena.")

        // Unas vueltas manipuladas (antes cerraban o colgaban la app) dan un error limpio.
        for vueltas in ["0", "4294967296", "9223372036854775807"] {
            let texto = String(decoding: cifrada, as: UTF8.self)
                .replacingOccurrences(of: "\(CopiaProtegida.iteracionesRecomendadas)", with: vueltas)
            #expect(await motivo { _ = try CifradoDeCopias.abrir(Data(texto.utf8), contrasena: "una contraseña larga") }
                == "El archivo no es una copia válida de EconoMy.")
        }

        #expect(await motivo { throw Copias.ErrorDeArchivo.demasiadoGrande } == "El archivo es demasiado grande para ser una copia de EconoMy.")
        #expect(await motivo { throw NSError(domain: "Prueba", code: 4) }
            == "No se ha podido restaurar y tus datos siguen como estaban.")
    }

    @Test("Tras restaurar, las pantallas se vuelven a montar y el aviso sale desde la raíz")
    func trasRestaurar() {
        let antes = ReinicioDePantallas.compartido.generacion
        RestauradorDeCopias.trasSustituirLosDatos(aviso: "Copia restaurada: 1 cuenta y 1 transacción.")
        #expect(ReinicioDePantallas.compartido.generacion == antes + 1)
        #expect(ErroresDeGuardado.compartido.titulo == "Copia de seguridad")
        #expect(ErroresDeGuardado.compartido.mensaje == "Copia restaurada: 1 cuenta y 1 transacción.")
        ErroresDeGuardado.compartido.mensaje = nil
        ErroresDeGuardado.compartido.titulo = ErroresDeGuardado.tituloAlGuardar
    }

    @Test("Antes de restaurar se dice qué se va a sustituir y que se puede deshacer")
    func textos() {
        let copia = copia()
        let pregunta = RestauradorDeCopias.pregunta(copia)
        #expect(pregunta.contains("1 cuenta y 1 transacción."))
        #expect(pregunta.contains("por si quieres deshacerlo"))
        #expect(RestauradorDeCopias.hecho(copia) == "Copia restaurada: 1 cuenta y 1 transacción.")
        let vacia = CopiaDeSeguridad(cuentas: [], categorias: [], movimientos: [])
        #expect(RestauradorDeCopias.hecho(vacia) == "Copia restaurada: 0 cuentas y 0 transacciones.")
        #expect(VistaCopiaDeSeguridad.explicacionDeRestaurar.contains("cifrados"))
    }
}
