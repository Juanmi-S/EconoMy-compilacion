import EconoMyCore
import Foundation
import os
import Synchronization

/// El registro de diagnóstico de la app (TRD, Rendimiento y observabilidad): los errores y
/// los tiempos medidos, guardados en un archivo aparte de los datos. Sin un Mac, es la única
/// forma de saber qué pasa en el iPhone.
///
/// No lleva ningún dato del usuario: cada línea es una fecha, una operación de una lista
/// cerrada, un tiempo y el dominio y el número del error (`EntradaDeDiagnostico`). Se puede
/// anotar desde cualquier hilo: el Atajo, la IA y las pantallas escriben en el mismo.
final class Diagnostico: Sendable {
    /// El de la app. En las pruebas y en las capturas no toca el disco.
    static let compartido = Diagnostico(archivo: ModoArranque.actual.enMemoria ? nil : archivoPorDefecto)

    private let archivo: URL?
    private let estado: Mutex<RegistroDeDiagnostico>

    /// Con `archivo`, el registro se lee de ahí y se guarda ahí tras cada línea; sin él, vive
    /// solo en memoria.
    init(archivo: URL?) {
        self.archivo = archivo
        var leido = RegistroDeDiagnostico()
        if let archivo {
            try? FileManager.default.createDirectory(
                at: archivo.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let datos = try? Data(contentsOf: archivo) {
                leido = RegistroDeDiagnostico.leido(de: datos)
            }
        }
        estado = Mutex(leido)
    }

    static var archivoPorDefecto: URL {
        URL.applicationSupportDirectory
            .appending(path: "Diagnostico", directoryHint: .isDirectory)
            .appending(path: "registro.json")
    }

    /// Una foto del registro tal como está ahora.
    var registro: RegistroDeDiagnostico {
        estado.withLock { $0 }
    }

    // MARK: Anotar

    func anotar(_ entrada: EntradaDeDiagnostico) {
        // Se escribe con el cerrojo echado: dos líneas a la vez no pueden llegar al disco al revés.
        estado.withLock { registro in
            registro.anotar(entrada)
            guardar(registro)
        }
        Self.alSistema(entrada)
    }

    /// Un error: se guardan su dominio y su número (y los de los errores que lleve debajo),
    /// nunca su descripción. Una espera cancelada no es un error.
    func error(_ operacion: OperacionDiagnosticada, _ error: any Error, segundos: Double? = nil) {
        guard !(error is CancellationError) else { return }
        anotar(EntradaDeDiagnostico(
            fecha: .now, operacion: operacion, segundos: segundos, errores: Self.codigos(de: error)))
    }

    /// Lo que ha tardado una operación que ha terminado bien.
    func tiempo(_ operacion: OperacionDiagnosticada, segundos: Double, cuenta: Int? = nil) {
        anotar(EntradaDeDiagnostico(fecha: .now, operacion: operacion, segundos: segundos, cuenta: cuenta))
    }

    func tiempo(_ operacion: OperacionDiagnosticada, desde inicio: ContinuousClock.Instant) {
        tiempo(operacion, segundos: Self.segundos(desde: inicio))
    }

    // MARK: Fallos que no lanzan un error

    /// El dominio de las líneas que anota la propia app (no un error del sistema): el registro no
    /// admite texto libre, así que «tiempo agotado» y «respuesta no válida» van como un código
    /// propio con un nombre fijo.
    static let dominioPropio = "EconoMy.Diagnostico"
    static let codigoTiempoAgotado = 1
    static let codigoRespuestaNoValida = 2
    private static let prefijoDeRespuestaNoValida = "respuestaNoValida_"

    /// El modelo no ha respondido a tiempo. Solo la operación y lo que se esperó.
    func tiempoAgotado(_ operacion: OperacionDiagnosticada, segundos: Double) {
        anotar(EntradaDeDiagnostico(
            fecha: .now, operacion: operacion, segundos: segundos,
            errores: [CodigoDeError(dominio: Self.dominioPropio, codigo: Self.codigoTiempoAgotado, tipo: "tiempoAgotado")]))
    }

    /// El modelo ha respondido algo que la app descarta. Se guarda el nombre del CAMPO que ha
    /// fallado (un identificador del código, como «tipo»), nunca su valor.
    func respuestaNoValida(_ operacion: OperacionDiagnosticada, campo: String) {
        anotar(EntradaDeDiagnostico(
            fecha: .now, operacion: operacion,
            errores: [CodigoDeError(
                dominio: Self.dominioPropio, codigo: Self.codigoRespuestaNoValida,
                tipo: Self.prefijoDeRespuestaNoValida + campo)]))
    }

    /// Lo que enseña la pantalla de Diagnóstico de una línea con error. Las dos de arriba se
    /// cuentan con palabras; el resto, con su dominio y su número.
    static func descripcion(de entrada: EntradaDeDiagnostico) -> String {
        guard entrada.errores.count == 1, let codigo = entrada.errores.first, codigo.dominio == dominioPropio else {
            return entrada.errores.map(\.texto).joined(separator: "\n")
        }
        switch codigo.codigo {
        case codigoTiempoAgotado:
            let espera = entrada.segundos.map { " (" + RegistroDeDiagnostico.segundos($0) + ")" } ?? ""
            return "Apple Intelligence no ha respondido a tiempo\(espera)."
        case codigoRespuestaNoValida:
            let campo = codigo.tipo?.dropFirst(prefijoDeRespuestaNoValida.count) ?? ""
            return campo.isEmpty
                ? "Apple Intelligence ha dado una respuesta no válida."
                : "Apple Intelligence ha dado una respuesta no válida en el campo «\(campo)»."
        default:
            return codigo.texto
        }
    }

    func vaciar() {
        estado.withLock { registro in
            registro.vaciar()
            guardar(registro)
        }
    }

    static func segundos(desde inicio: ContinuousClock.Instant) -> Double {
        let transcurrido = ContinuousClock.now - inicio
        return Double(transcurrido.components.seconds) + Double(transcurrido.components.attoseconds) / 1e18
    }

    /// El dominio y el número del error y de los que lleve debajo, del de más arriba al de
    /// más abajo; del de arriba, también el nombre de su caso si es una enumeración. Es lo
    /// único que se guarda de un error.
    static func codigos(de error: any Error) -> [CodigoDeError] {
        var codigos: [CodigoDeError] = []
        var pendiente: NSError? = error as NSError
        while let actual = pendiente, codigos.count < 6 {
            codigos.append(CodigoDeError(
                dominio: actual.domain, codigo: actual.code, tipo: codigos.isEmpty ? caso(de: error) : nil))
            pendiente = actual.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return codigos
    }

    /// El nombre del caso de un error que es una enumeración de Swift: «guardrailViolation» en
    /// un error del modelo dice que fue el filtro, y no el contexto ni el idioma. Solo el
    /// nombre: lo que el caso lleve dentro no se mira.
    static func caso(de error: any Error) -> String? {
        let espejo = Mirror(reflecting: error)
        guard espejo.displayStyle == .enum else { return nil }
        // Un caso con datos dentro: su etiqueta es el nombre del caso.
        if let etiqueta = espejo.children.first?.label { return etiqueta }
        // Un caso sin datos: su nombre, salvo que el tipo se describa a sí mismo (ahí podría
        // decir cualquier cosa).
        guard !(error is any CustomStringConvertible), !(error is any CustomDebugStringConvertible) else { return nil }
        return String(describing: error)
    }

    // MARK: Archivo

    private func guardar(_ registro: RegistroDeDiagnostico) {
        guard let archivo, let datos = try? registro.codificado() else { return }
        // El Atajo de Apple Pay puede escribir con el iPhone recién bloqueado.
        try? datos.write(to: archivo, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // MARK: Exportar

    /// «0.1.0 (1)».
    static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let compilacion = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(compilacion))"
    }

    /// «iOS 26.1.0».
    static var sistema: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "iOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    /// El registro como texto, igual que va en el archivo exportado.
    func texto(generado: Date = .now) -> String {
        registro.texto(version: Self.version, sistema: Self.sistema, generado: generado)
    }

    /// Escribe el registro en un archivo de texto temporal, para compartirlo o guardarlo en
    /// Archivos. `nil` si no se ha podido escribir.
    func exportar(a carpeta: URL = FileManager.default.temporaryDirectory) -> URL? {
        let destino = carpeta.appending(path: "EconoMy-diagnostico.txt")
        do {
            try Data(texto().utf8).write(to: destino, options: .atomic)
            return destino
        } catch {
            return nil
        }
    }

    // MARK: Registro del sistema

    /// Un registro de `os.Logger` por área (TRD). Las líneas no llevan datos del usuario, así
    /// que van en claro.
    private static let delSistema: [AreaDeDiagnostico: Logger] = {
        let app = Bundle.main.bundleIdentifier ?? "economy"
        return Dictionary(uniqueKeysWithValues: AreaDeDiagnostico.allCases.map { area in
            (area, Logger(subsystem: "\(app).\(area.rawValue)", category: "diagnostico"))
        })
    }()

    private static func alSistema(_ entrada: EntradaDeDiagnostico) {
        guard let registro = delSistema[entrada.operacion.area] else { return }
        let linea = RegistroDeDiagnostico.linea(entrada)
        if entrada.esError {
            registro.error("\(linea, privacy: .public)")
        } else {
            registro.info("\(linea, privacy: .public)")
        }
    }
}
