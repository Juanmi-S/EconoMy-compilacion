import CryptoKit
import EconoMyCore
import Foundation
import SwiftData

/// Crea y restaura copias de seguridad a partir de la base de datos.
@MainActor
enum Copias {

    /// `ajustes` es de donde se recogen los ajustes de negocio que viven fuera de la base de datos
    /// (`AjustesDeNegocio`); solo cambia en las pruebas.
    static func crear(contexto: ModelContext, ajustes: UserDefaults = .standard) throws -> CopiaDeSeguridad {
        let cuentas = try contexto.fetch(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        let categorias = try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        let movimientos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>(sortBy: [SortDescriptor(\.fecha)]))
        let reglas = try contexto.fetch(FetchDescriptor<ReglaGuardada>(sortBy: [SortDescriptor(\.creadaEn)]))
        let tickets = try contexto.fetch(FetchDescriptor<TicketGuardado>(sortBy: [SortDescriptor(\.creadoEn)]))
        let presupuestos = try contexto.fetch(FetchDescriptor<PresupuestoGuardado>())
        let activos = try contexto.fetch(FetchDescriptor<ActivoGuardado>())
        let operaciones = try contexto.fetch(FetchDescriptor<OperacionGuardada>(sortBy: [SortDescriptor(\.fecha)]))
        let precios = try contexto.fetch(FetchDescriptor<PrecioGuardado>(sortBy: [SortDescriptor(\.fecha)]))
        let planes = try contexto.fetch(FetchDescriptor<PlanGuardado>())
        let metas = try contexto.fetch(FetchDescriptor<MetaGuardada>())
        let lotes = try contexto.fetch(FetchDescriptor<LoteGuardado>(sortBy: [SortDescriptor(\.fecha)]))
        let ajustesRecurrentes = try contexto.fetch(FetchDescriptor<AjusteRecurrenteGuardado>(sortBy: [SortDescriptor(\.creadoEn)]))
        return CopiaDeSeguridad(
            cuentas: cuentas.map(\.nucleo),
            categorias: categorias.map(\.nucleo),
            movimientos: movimientos.map(\.nucleo),
            reglas: reglas.map(\.nucleo),
            tickets: tickets.compactMap(\.adjunto),
            presupuestos: presupuestos.map(\.nucleo),
            activos: activos.map(\.nucleo),
            operaciones: operaciones.map(\.nucleo),
            precios: precios.map(\.nucleo),
            planes: planes.map(\.nucleo),
            metas: metas.map(\.nucleo),
            lotes: lotes.map(\.nucleo),
            ajustesRecurrentes: ajustesRecurrentes.map(\.nucleo),
            ajustes: AjustesDeNegocio.recoger(de: ajustes))
    }

    /// Comprueba una copia recién creada con la misma validación que se aplica al restaurarla
    /// (`CopiaDeSeguridad.validar`, la de `abrir`). Si no la pasa, deja una línea en el registro
    /// de diagnóstico y devuelve lo que hay que decirle al usuario; `nil` si la pasa. Quien exporta
    /// la deja exportar igualmente: una copia imperfecta es mejor que ninguna.
    static func avisoAlExportar(_ copia: CopiaDeSeguridad, registro: Diagnostico = .compartido) -> String? {
        do {
            try copia.validar()
            return nil
        } catch {
            registro.error(.copiaDeSeguridad, error)
            let problema = (error as? ProblemaDeCopia).map { " \($0.texto)" } ?? ""
            return "La copia se ha guardado, pero puede que no se deje restaurar.\(problema) "
                + "No borres nada todavía: revisa esos datos en EconoMy y haz otra copia."
        }
    }

    // MARK: Restaurar

    /// Dónde se guarda la red de la restauración y con qué clave se cifra. Las pruebas usan
    /// otra carpeta y otra clave.
    struct Red {
        var carpeta: URL
        var clave: () throws -> SymmetricKey

        static var deLaApp: Red { Red(carpeta: CopiaAutomatica.carpeta, clave: LlaveroDeCopias.clave) }
    }

    /// Sustituye todos los datos por los de la copia, con red:
    /// 1. La copia se comprueba entera antes de tocar nada (`CopiaDeSeguridad.validar`).
    /// 2. Los datos de ahora se guardan cifrados (con los originales de los tickets que se van a
    ///    borrar) para poder deshacerlo.
    /// 3. Si algo falla a medias, todo vuelve a como estaba.
    /// Una vez guardados los datos, se ponen los ajustes de la copia (`AjustesDeNegocio`); una
    /// copia antigua, sin ellos, deja los ajustes de ahora pero sin lo que apunte a cuentas que
    /// la copia no trae (fondo de emergencia, cuentas recordadas).
    ///
    /// `ajustes` y `guardado` solo se cambian en las pruebas: los primeros para no tocar los
    /// ajustes de verdad, el segundo para provocar el fallo.
    static func restaurar(
        _ copia: CopiaDeSeguridad, en contexto: ModelContext, red: Red = .deLaApp,
        ajustes: UserDefaults = .standard,
        guardado: (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        try copia.validar()
        try restaurarSinValidar(copia, en: contexto, red: red, ajustes: ajustes, guardado: guardado)
    }

    /// Todo lo de `restaurar` salvo comprobar la copia. `deshacerRestauracion` entra por aquí: la
    /// red la hizo la app con sus propios datos y va cifrada con su clave, así que tiene que poder
    /// volver tal como estaba aunque esos datos no pasaran hoy la validación de una copia ajena
    /// (ids repetidos que el almacén admite, por ejemplo); si no, quedarían atrapados.
    private static func restaurarSinValidar(
        _ copia: CopiaDeSeguridad, en contexto: ModelContext, red: Red, ajustes: UserDefaults,
        guardado: (ModelContext) throws -> Void
    ) throws {
        let clave = try red.clave()
        let nueva = CopiaAutomatica.enPreparacion(red.carpeta)
        do {
            // Lo que aún no esté guardado se guarda antes: la red tiene que llevarlo.
            if contexto.hasChanges { try contexto.save() }
            let actual = try crear(contexto: contexto, ajustes: ajustes)
            let quedan = Set(copia.tickets.map(\.id))
            let seVan = try contexto.fetch(FetchDescriptor<TicketGuardado>()).lazy
                .filter { !quedan.contains($0.id) && ($0.archivo != nil || !$0.textoOriginal.isEmpty) }
                .map { OriginalDeTicket(id: $0.id, tipoArchivo: $0.tipoArchivo, textoOriginal: $0.textoOriginal, archivo: $0.archivo) }
            try CopiaAutomatica.guardar(actual, originales: seVan, en: nueva, clave: clave)

            try sustituir(por: copia, en: contexto) { id in
                // Un ticket que vuelve recupera su original si la red anterior lo guardó.
                CopiaAutomatica.original(de: id, en: red.carpeta, clave: clave)
            }
            try guardado(contexto)
        } catch {
            contexto.rollback()
            CopiaAutomatica.borrar(nueva)
            throw error
        }
        // Los datos ya están restaurados: los ajustes que van con ellos, también.
        // Una copia antigua, sin bloque de ajustes, conserva los de ahora, pero pasados por la
        // limpieza de referencias rotas: no pueden apuntar a cuentas que ya no existen.
        let deLaCopia = copia.ajustes ?? AjustesDeNegocio.recoger(de: ajustes)
        AjustesDeNegocio.aplicar(deLaCopia, cuentas: Set(copia.cuentas.map(\.id)), en: ajustes)
        // Si la red nueva no se puede poner en su sitio, mejor
        // ninguna que la de una restauración anterior.
        do {
            try CopiaAutomatica.sustituir(red.carpeta, por: nueva)
        } catch {
            CopiaAutomatica.borrar(red.carpeta)
            CopiaAutomatica.borrar(nueva)
        }
    }

    /// Cuándo se hizo la última restauración que se puede deshacer; `nil` si no hay ninguna.
    static func ultimaRestauracion(red: Red = .deLaApp) -> Date? {
        CopiaAutomatica.fecha(en: red.carpeta)
    }

    /// Deshace la última restauración: vuelven los datos de justo antes, con los originales de
    /// sus tickets. Los de ahora pasan a ser la red, así que deshacer se puede deshacer.
    static func deshacerRestauracion(
        en contexto: ModelContext, red: Red = .deLaApp, ajustes: UserDefaults = .standard,
        guardado: (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        let anterior = try CopiaAutomatica.leer(de: red.carpeta, clave: try red.clave())
        try restaurarSinValidar(anterior, en: contexto, red: red, ajustes: ajustes, guardado: guardado)
    }

    /// Deja en el contexto, sin guardar, los datos de la copia en lugar de los que hay. La
    /// conversación con Emy y sus alias hablan de los datos anteriores: se borran.
    private static func sustituir(
        por copia: CopiaDeSeguridad, en contexto: ModelContext, original: (UUID) -> OriginalDeTicket?
    ) throws {
        for movimiento in try contexto.fetch(FetchDescriptor<MovimientoGuardado>()) { contexto.delete(movimiento) }
        for cuenta in try contexto.fetch(FetchDescriptor<CuentaGuardada>()) { contexto.delete(cuenta) }
        for categoria in try contexto.fetch(FetchDescriptor<CategoriaGuardada>()) { contexto.delete(categoria) }
        for regla in try contexto.fetch(FetchDescriptor<ReglaGuardada>()) { contexto.delete(regla) }
        for presupuesto in try contexto.fetch(FetchDescriptor<PresupuestoGuardado>()) { contexto.delete(presupuesto) }
        for activo in try contexto.fetch(FetchDescriptor<ActivoGuardado>()) { contexto.delete(activo) }
        for operacion in try contexto.fetch(FetchDescriptor<OperacionGuardada>()) { contexto.delete(operacion) }
        for precio in try contexto.fetch(FetchDescriptor<PrecioGuardado>()) { contexto.delete(precio) }
        for plan in try contexto.fetch(FetchDescriptor<PlanGuardado>()) { contexto.delete(plan) }
        for meta in try contexto.fetch(FetchDescriptor<MetaGuardada>()) { contexto.delete(meta) }
        for lote in try contexto.fetch(FetchDescriptor<LoteGuardado>()) { contexto.delete(lote) }
        for ajuste in try contexto.fetch(FetchDescriptor<AjusteRecurrenteGuardado>()) { contexto.delete(ajuste) }
        for mensaje in try contexto.fetch(FetchDescriptor<MensajeEmyGuardado>()) { contexto.delete(mensaje) }
        for alias in try contexto.fetch(FetchDescriptor<AliasEmyGuardado>()) { contexto.delete(alias) }

        for (orden, cuenta) in copia.cuentas.enumerated() {
            contexto.insert(CuentaGuardada(cuenta, orden: orden))
        }
        for categoria in copia.categorias { contexto.insert(CategoriaGuardada(categoria)) }
        for movimiento in copia.movimientos { contexto.insert(MovimientoGuardado(movimiento)) }
        for regla in copia.reglas { contexto.insert(ReglaGuardada(regla)) }
        for presupuesto in copia.presupuestos { contexto.insert(PresupuestoGuardado(presupuesto)) }
        for activo in copia.activos { contexto.insert(ActivoGuardado(activo)) }
        for operacion in copia.operaciones { contexto.insert(OperacionGuardada(operacion)) }
        for precio in copia.precios { contexto.insert(PrecioGuardado(precio)) }
        for plan in copia.planes { contexto.insert(PlanGuardado(plan)) }
        for meta in copia.metas { contexto.insert(MetaGuardada(meta)) }
        for lote in copia.lotes { contexto.insert(LoteGuardado(lote)) }
        for ajuste in copia.ajustesRecurrentes { contexto.insert(AjusteRecurrenteGuardado(ajuste)) }

        // Los tickets no se borran y se vuelven a crear: el que sigue estando en la copia
        // conserva su fila y, con ella, su PDF o su foto, que la copia no lleva.
        var existentes: [UUID: TicketGuardado] = [:]
        for ticket in try contexto.fetch(FetchDescriptor<TicketGuardado>()) {
            if existentes[ticket.id] == nil {
                existentes[ticket.id] = ticket
            } else {
                contexto.delete(ticket)
            }
        }
        for adjunto in copia.tickets {
            if let fila = existentes.removeValue(forKey: adjunto.id) {
                fila.actualizar(con: adjunto)
            } else {
                let suyo = original(adjunto.id)
                contexto.insert(TicketGuardado(
                    adjunto.ticket, movimientoID: adjunto.movimientoID, texto: suyo?.textoOriginal ?? "",
                    archivo: suyo?.archivo, tipoArchivo: suyo?.tipoArchivo ?? "", id: adjunto.id,
                    creadoEn: adjunto.creadoEn))
            }
        }
        for sobrante in existentes.values { contexto.delete(sobrante) }
    }

    // MARK: Leer un archivo de copia

    /// Lo que puede ser un archivo de copia recién elegido.
    enum ArchivoDeCopia {
        /// Va cifrada: hace falta la contraseña para abrirla.
        case protegida(Data)
        case abierta(CopiaDeSeguridad)
    }

    enum ErrorDeArchivo: Error, Equatable {
        case demasiadoGrande
    }

    /// Una copia de muchos años no pasa de unos megas. Por encima de esto no es una copia.
    nonisolated static let tamanoMaximo = 200 * 1024 * 1024

    /// Lee el archivo elegido. Una copia sin cifrar se comprueba entera aquí mismo.
    ///
    /// Leer, decodificar y validar van fuera del hilo de la pantalla (una copia grande la dejaría
    /// parada). El acceso con ámbito de seguridad abarca todo el trabajo: se cierra cuando el
    /// trabajo en segundo plano ya ha terminado. `alTrabajar` se llama al empezar a trabajar, ya
    /// fuera del hilo principal: es la costura mínima que usan las pruebas para ver en qué hilo se lee.
    nonisolated static func leer(_ url: URL, alTrabajar: @escaping @Sendable () -> Void = {}) async throws -> ArchivoDeCopia {
        let acceso = url.startAccessingSecurityScopedResource()
        defer { if acceso { url.stopAccessingSecurityScopedResource() } }
        return try await Task.detached(priority: .userInitiated) {
            alTrabajar()
            // Un proveedor de archivos que no dé el tamaño no debe hacer fallar la lectura:
            // el tamaño de lo leído se comprueba igualmente después.
            if let tamano = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, tamano > Copias.tamanoMaximo {
                throw ErrorDeArchivo.demasiadoGrande
            }
            let datos = try Data(contentsOf: url)
            guard datos.count <= Copias.tamanoMaximo else { throw ErrorDeArchivo.demasiadoGrande }
            return CopiaProtegida.esProtegida(datos) ? ArchivoDeCopia.protegida(datos) : ArchivoDeCopia.abierta(try Copias.abrir(datos))
        }.value
    }

    /// El contenido de una copia sin cifrar (o ya descifrada), comprobado. No toca la base de
    /// datos: puede llamarse fuera del hilo principal.
    nonisolated static func abrir(_ datos: Data) throws -> CopiaDeSeguridad {
        let copia = try CopiaDeSeguridad.decodificar(datos)
        try copia.validar()
        return copia
    }

    /// Por qué no se ha podido leer, abrir o restaurar una copia, dicho para el usuario.
    /// En un error inesperado no enseña su código: quien llama lo anota en Diagnóstico.
    static func motivo(_ error: any Error) -> String {
        motivoConocido(error)
            ?? "No se ha podido restaurar y tus datos siguen como estaban."
    }

    /// Anota en Diagnóstico un error que `motivo` no sabe explicar (el dominio y el número son
    /// la única pista de lo que ha pasado). Los que sí explica no son un fallo de la app.
    static func anotarSiEsInesperado(_ error: any Error) {
        if motivoConocido(error) == nil { Diagnostico.compartido.error(.restaurarCopia, error) }
    }

    private static func motivoConocido(_ error: any Error) -> String? {
        switch error {
        case ErrorCopiaProtegida.contrasenaIncorrecta:
            "La contraseña no es la buena."
        case ErrorCopiaProtegida.versionNoCompatible, ErrorCopiaDeSeguridad.versionNoCompatible:
            "Esta copia es de una versión más nueva de EconoMy. Actualiza la app para restaurarla."
        case let problema as ProblemaDeCopia:
            "Esta copia no se puede restaurar. \(problema.texto) No se ha cambiado nada."
        case ErrorDeArchivo.demasiadoGrande:
            "El archivo es demasiado grande para ser una copia de EconoMy."
        case is DecodingError, ErrorCopiaProtegida.noEsCopiaProtegida, ErrorCopiaProtegida.archivoDanado:
            "El archivo no es una copia válida de EconoMy."
        default:
            nil
        }
    }

    /// Nombre del archivo de copia: "EconoMy-2026-12-01".
    static func nombreArchivo(_ fecha: Date) -> String {
        let formato = DateFormatter()
        formato.dateFormat = "yyyy-MM-dd"
        return "EconoMy-\(formato.string(from: fecha))"
    }
}
