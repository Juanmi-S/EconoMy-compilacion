import EconoMyCore
import Foundation
import SwiftData
import Synchronization
import Testing
import UserNotifications
@testable import EconoMy

/// Un centro de avisos de mentira: apunta lo que se le pide y puede negarse a programar.
final class CentroDePrueba: CentroDeAvisos {
    struct Estado {
        var permiso: PermisoDeAvisos
        var concedeAlPreguntar: Bool
        var falla: Bool
        var programados: [Aviso] = []
        var intentos = 0
        var preguntas = 0
    }

    struct Fallo: Error, CustomNSError {
        static var errorDomain: String { "PruebaDeAvisos" }
        var errorCode: Int { 5 }
    }

    private let estado: Mutex<Estado>

    init(permiso: PermisoDeAvisos = .concedido, concedeAlPreguntar: Bool = true, falla: Bool = false) {
        estado = Mutex(Estado(permiso: permiso, concedeAlPreguntar: concedeAlPreguntar, falla: falla))
    }

    func permiso() async -> PermisoDeAvisos {
        estado.withLock { $0.permiso }
    }

    func pedirPermiso() async -> Bool {
        estado.withLock { estado in
            estado.preguntas += 1
            estado.permiso = estado.concedeAlPreguntar ? .concedido : .denegado
            return estado.concedeAlPreguntar
        }
    }

    func programar(_ aviso: Aviso) async throws {
        let falla = estado.withLock { estado in
            estado.intentos += 1
            guard !estado.falla else { return true }
            // Como iOS: un aviso con el mismo identificador sustituye al anterior.
            estado.programados.removeAll { $0.id == aviso.id }
            estado.programados.append(aviso)
            return false
        }
        if falla { throw Fallo() }
    }

    func pendientes() async -> [String] {
        estado.withLock { $0.programados.filter { $0.espera != nil }.map(\.id) }
    }

    func cancelar(_ ids: [String]) {
        estado.withLock { estado in
            estado.programados.removeAll { ids.contains($0.id) }
        }
    }

    var programados: [Aviso] { estado.withLock { $0.programados } }
    /// Cuántas veces se ha intentado programar un aviso, saliera bien o mal.
    var intentos: Int { estado.withLock { $0.intentos } }
    /// Cuántas veces se le ha enseñado al usuario la pregunta de iOS.
    var preguntas: Int { estado.withLock { $0.preguntas } }

    func arreglar() {
        estado.withLock { $0.falla = false }
    }
}

/// Una IA apagada: el resumen del mes sale con las líneas de la plantilla.
struct IAApagada: ServicioIA {
    var disponible: Bool { false }

    func sugerirCategoria(comercio: String, importe: Decimal, categorias: [String], ejemplos: [EjemploCategoria]) async -> String? { nil }
    func interpretarApunte(_ texto: String, hoy: Date, categorias: [String], cuentas: [String]) async -> BorradorApunte? { nil }
    func leerTicket(_ texto: String) async -> Ticket? { nil }
    func interpretarConsulta(_ pregunta: String, categorias: [String], comercios: [String], anterior: Consulta?) async -> Consulta? { nil }
    func redactarResumen(_ hechos: [String], mes: String) async -> String? { nil }
}

/// Paso 5.5: los avisos se ven con la app abierta, ninguno se da por enviado antes de que iOS
/// lo acepte, el permiso se pide cuando hay un primer aviso que dar y todos llevan la
/// categoría que los oculta en la pantalla bloqueada.
@MainActor
@Suite("Avisos", .serialized)
struct AvisosTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12)) ?? .now

    private func dia(_ mes: Int, _ dia: Int) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: mes, day: dia, hour: 9)) ?? .now
    }

    private typealias Pago = (fecha: Date, importe: Decimal, comercio: String, categoria: UUID?)

    /// Unos ajustes propios con el bloqueo apagado: los avisos llevan importes. Sin la clave, el
    /// bloqueo cuenta como activado (de serie lo está) y los avisos no llevan cifras.
    private func ajustesDePrueba() throws -> UserDefaults {
        let ajustes = try #require(UserDefaults(suiteName: "avisos-\(UUID().uuidString)"))
        ajustes.set(false, forKey: Avisos.claveBloqueo)
        return ajustes
    }

    /// Unos ajustes propios con el bloqueo activado: los avisos no llevan importes.
    private func ajustesConBloqueo() throws -> UserDefaults {
        let ajustes = try #require(UserDefaults(suiteName: "avisos-\(UUID().uuidString)"))
        ajustes.set(true, forKey: Avisos.claveBloqueo)
        return ajustes
    }

    /// Una base de datos con una cuenta, las categorías de serie y los pagos que se le digan.
    private func baseDeDatos(pagos: [Pago] = []) -> (ModelContext, [Categoria]) {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let cuenta = Cuenta(nombre: "Banco Azul", entidad: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: dia(1, 1))
        contexto.insert(CuentaGuardada(cuenta))
        let categorias = Categoria.iniciales()
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        for pago in pagos {
            contexto.insert(MovimientoGuardado(Movimiento(
                fecha: pago.fecha, importe: pago.importe, comercio: pago.comercio,
                cuentaID: cuenta.id, categoriaID: pago.categoria)))
        }
        try? contexto.save()
        return (contexto, categorias)
    }

    /// Un gimnasio que se cobra el día 20 de cada mes, de junio a noviembre.
    private var gimnasio: [Pago] {
        (6...11).map { mes -> Pago in (dia(mes, 20), -35, "Gimnasio Centro", nil) }
    }

    private var compraDeNoviembre: [Pago] {
        [(dia(11, 12), -42, "Super La Plaza", nil)]
    }

    // MARK: La categoría que oculta los avisos

    @Test("Todo aviso que se le da a iOS lleva la categoría que lo oculta en la pantalla bloqueada")
    func categoria() throws {
        let (contexto, _) = baseDeDatos(pagos: gimnasio)
        let recurrentes = DatosDeControl(contexto: contexto).recurrentes(hoy: hoy)
        let deUnPago = try #require(AvisosDeControl.avisosDePagos(recurrentes, hoy: hoy, conImportes: true).first)
        let avisos = [
            Recordatorios.avisoDeCopia(desde: hoy, ahora: hoy),
            deUnPago,
            Aviso(id: "presupuesto", cuerpo: "Supermercado ha llegado a su límite: llevas 300 € de 300 € este mes."),
            Aviso(id: "resumen", titulo: "Noviembre, en pocas líneas", cuerpo: "Gastaste 1.200 €."),
        ]
        for aviso in avisos {
            let peticion = CentroDelSistema.peticion(aviso)
            #expect(peticion.content.categoryIdentifier == Avisos.categoria, "\(aviso.id)")
            #expect(peticion.identifier == aviso.id)
            #expect(peticion.content.body == aviso.cuerpo)
            #expect(peticion.content.title == aviso.titulo)
        }
        let delSistema = Avisos.categoriaDelSistema
        #expect(delSistema.identifier == Avisos.categoria)
        #expect(delSistema.hiddenPreviewsBodyPlaceholder == "Aviso de EconoMy")
    }

    @Test("Un aviso para ahora no lleva disparador; uno para después, los segundos que faltan")
    func disparador() throws {
        #expect(CentroDelSistema.peticion(Aviso(id: "ya", cuerpo: "Ya")).trigger == nil)
        let despues = CentroDelSistema.peticion(Aviso(id: "luego", cuerpo: "Luego", espera: 3600))
        let disparador = try #require(despues.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(disparador.timeInterval == 3600)
        #expect(!disparador.repeats)
        #expect(CentroDelSistema.peticion(Aviso(id: "mudo", cuerpo: "Mudo", conSonido: false)).content.sound == nil)
        #expect(despues.content.sound != nil)
    }

    @Test("Con la app abierta, los avisos se enseñan igual que con la app cerrada")
    func conLaAppAbierta() {
        let opciones = DelegadoDeAvisos.conLaAppAbierta
        #expect(opciones.contains(.banner))
        #expect(opciones.contains(.list))
        #expect(opciones.contains(.sound))
    }

    @Test("En las pruebas y las capturas la app no avisa ni pregunta nada")
    func centroMudo() async {
        #expect(Avisos.centro is CentroMudo)
        let puede = await CentroMudo().puedeAvisar()
        #expect(puede)
        let pendientes = await CentroMudo().pendientes()
        #expect(pendientes.isEmpty)
    }

    @Test("Los avisos llevan importes solo si el bloqueo está apagado; sin la clave, no")
    func conImportes() throws {
        let sinClave = try #require(UserDefaults(suiteName: "avisos-\(UUID().uuidString)"))
        #expect(!Avisos.conImportes(sinClave))
        #expect(Avisos.bloqueoActivado(sinClave))

        let activado = try ajustesConBloqueo()
        #expect(!Avisos.conImportes(activado))

        let apagado = try ajustesDePrueba()
        #expect(Avisos.conImportes(apagado))
        #expect(!Avisos.bloqueoActivado(apagado))
    }

    // MARK: El resumen del mes

    @Test("Con el bloqueo activado, el resumen del mes no lleva cifras y dice dónde verlo")
    func resumenConBloqueo() async throws {
        let (contexto, _) = baseDeDatos(pagos: compraDeNoviembre)
        let ajustes = try ajustesConBloqueo()
        let centro = CentroDePrueba()
        await ServicioEmy.enviarResumenSiToca(contexto: contexto, ia: IAApagada(), hoy: hoy, centro: centro, ajustes: ajustes)
        let aviso = try #require(centro.programados.first)
        #expect(aviso.cuerpo == "Ya tienes el resumen de noviembre. Pregúntaselo a Emy.")
        #expect(!aviso.cuerpo.contains("€"))
        #expect(aviso.cuerpo.rangeOfCharacter(from: .decimalDigits) == nil)
        #expect(ajustes.string(forKey: ServicioEmy.claveResumen) == Mes(contiene: hoy).anterior.description)
    }

    @Test("Con el bloqueo apagado, el resumen del mes lleva las cifras de la plantilla")
    func resumenSinBloqueo() async throws {
        let (contexto, _) = baseDeDatos(pagos: compraDeNoviembre)
        let ajustes = try ajustesDePrueba()
        let centro = CentroDePrueba()
        await ServicioEmy.enviarResumenSiToca(contexto: contexto, ia: IAApagada(), hoy: hoy, centro: centro, ajustes: ajustes)
        let aviso = try #require(centro.programados.first)
        #expect(aviso.cuerpo.contains("€"))
    }

    @Test("Si programar el resumen falla, no queda como enviado y sale la próxima vez")
    func resumenFallido() async throws {
        let (contexto, _) = baseDeDatos(pagos: compraDeNoviembre)
        let ajustes = try ajustesDePrueba()
        let centro = CentroDePrueba(falla: true)

        await ServicioEmy.enviarResumenSiToca(contexto: contexto, ia: IAApagada(), hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.intentos == 1)
        #expect(centro.programados.isEmpty)
        #expect(ajustes.string(forKey: ServicioEmy.claveResumen) == nil)

        centro.arreglar()
        await ServicioEmy.enviarResumenSiToca(contexto: contexto, ia: IAApagada(), hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.programados.map(\.id) == ["resumen-\(Mes(contiene: hoy).anterior)"])
        #expect(ajustes.string(forKey: ServicioEmy.claveResumen) == Mes(contiene: hoy).anterior.description)
        #expect(centro.programados.first?.titulo.contains("en pocas líneas") == true)

        // Ya enviado: no se repite.
        await ServicioEmy.enviarResumenSiToca(contexto: contexto, ia: IAApagada(), hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.intentos == 2)
    }

    @Test("Sin permiso, el resumen no se da por enviado; si se concede después, llega")
    func resumenSinPermiso() async throws {
        let (contexto, _) = baseDeDatos(pagos: compraDeNoviembre)
        let ajustes = try ajustesDePrueba()
        let denegado = CentroDePrueba(permiso: .denegado)
        await ServicioEmy.enviarResumenSiToca(contexto: contexto, ia: IAApagada(), hoy: hoy, centro: denegado, ajustes: ajustes)
        #expect(denegado.intentos == 0)
        #expect(denegado.preguntas == 0)
        #expect(ajustes.string(forKey: ServicioEmy.claveResumen) == nil)

        let concedido = CentroDePrueba()
        await ServicioEmy.enviarResumenSiToca(contexto: contexto, ia: IAApagada(), hoy: hoy, centro: concedido, ajustes: ajustes)
        #expect(concedido.programados.count == 1)
    }

    @Test("El permiso se pide cuando hay un primer resumen que enviar, no antes")
    func resumenPideElPermiso() async throws {
        let ajustes = try ajustesDePrueba()
        let sinNada = CentroDePrueba(permiso: .sinDecidir)
        let (vacio, _) = baseDeDatos()
        await ServicioEmy.enviarResumenSiToca(contexto: vacio, ia: IAApagada(), hoy: hoy, centro: sinNada, ajustes: ajustes)
        #expect(sinNada.preguntas == 0)

        let centro = CentroDePrueba(permiso: .sinDecidir)
        let (contexto, _) = baseDeDatos(pagos: compraDeNoviembre)
        await ServicioEmy.enviarResumenSiToca(contexto: contexto, ia: IAApagada(), hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.preguntas == 1)
        #expect(centro.programados.count == 1)
    }

    // MARK: Presupuestos

    /// Un presupuesto de 100 € con 90 € gastados este mes.
    private func conPresupuesto() -> (ModelContext, UUID) {
        let (contexto, categorias) = baseDeDatos()
        let propia = categorias[2].id
        contexto.insert(PresupuestoGuardado(Presupuesto(categoriaID: propia, limite: 100, avisar: true)))
        let cuenta = (try? contexto.fetch(FetchDescriptor<CuentaGuardada>()))?.first?.id
        contexto.insert(MovimientoGuardado(Movimiento(
            fecha: dia(12, 3), importe: -90, comercio: "Super La Plaza", cuentaID: cuenta, categoriaID: propia)))
        try? contexto.save()
        return (contexto, propia)
    }

    @Test("El aviso de un presupuesto al 80 % sale una vez")
    func presupuesto() async throws {
        let (contexto, categoria) = conPresupuesto()
        let ajustes = try ajustesDePrueba()
        let centro = CentroDePrueba()
        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        let aviso = try #require(centro.programados.first)
        #expect(centro.programados.count == 1)
        #expect(aviso.id.hasPrefix("presupuesto-\(categoria.uuidString)-"))
        #expect(aviso.id.hasSuffix("-80"))
        #expect(aviso.espera == nil)
        #expect(AvisosDeControl.leerEnviados(ajustes).map(\.umbral) == [80])

        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.intentos == 1)
    }

    @Test("El aviso de un presupuesto lleva importes con el bloqueo apagado y no con él activado")
    func presupuestoSegunElBloqueo() async throws {
        let (contexto, _) = conPresupuesto()
        let ajustesSin = try ajustesDePrueba()
        let ajustesCon = try ajustesConBloqueo()
        let sinBloqueo = CentroDePrueba()
        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: hoy, centro: sinBloqueo, ajustes: ajustesSin)
        let conCifras = try #require(sinBloqueo.programados.first)
        #expect(conCifras.cuerpo.contains("€"))

        let conBloqueo = CentroDePrueba()
        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: hoy, centro: conBloqueo, ajustes: ajustesCon)
        let sinCifras = try #require(conBloqueo.programados.first)
        #expect(!sinCifras.cuerpo.contains("€"))
        #expect(sinCifras.cuerpo.contains("%"))
    }

    @Test("Si el aviso de un presupuesto falla, no queda como enviado y sale la próxima vez")
    func presupuestoFallido() async throws {
        let (contexto, _) = conPresupuesto()
        let ajustes = try ajustesDePrueba()
        let centro = CentroDePrueba(falla: true)
        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.intentos == 1)
        #expect(AvisosDeControl.leerEnviados(ajustes).isEmpty)

        centro.arreglar()
        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.programados.count == 1)
        #expect(AvisosDeControl.leerEnviados(ajustes).count == 1)
    }

    @Test("Desde un Atajo no se pide el permiso: el aviso espera a que se abra la app")
    func presupuestoDesdeUnAtajo() async throws {
        let (contexto, _) = conPresupuesto()
        let ajustes = try ajustesDePrueba()
        let centro = CentroDePrueba(permiso: .sinDecidir)
        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: hoy, preguntar: false, centro: centro, ajustes: ajustes)
        #expect(centro.preguntas == 0)
        #expect(centro.intentos == 0)
        #expect(AvisosDeControl.leerEnviados(ajustes).isEmpty)

        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.preguntas == 1)
        #expect(centro.programados.count == 1)
    }

    @Test("Al crear un presupuesto no se avisa de lo que ya se ve en pantalla")
    func presupuestoRecienCreado() async throws {
        let (contexto, _) = conPresupuesto()
        let ajustes = try ajustesDePrueba()
        AvisosDeControl.darPorAvisado(contexto: contexto, hoy: hoy, ajustes: ajustes)
        #expect(AvisosDeControl.leerEnviados(ajustes).count == 1)

        let centro = CentroDePrueba()
        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.intentos == 0)
    }

    // MARK: Pagos recurrentes

    @Test("El aviso de un pago recurrente se programa dos días antes, a las 10:00")
    func pagoRecurrente() async throws {
        let (contexto, _) = baseDeDatos(pagos: gimnasio)
        let centro = CentroDePrueba()
        let ajustes = try ajustesDePrueba()
        await AvisosDeControl.programarPagos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        let aviso = try #require(centro.programados.first)
        #expect(centro.programados.count == 1)
        #expect(aviso.id.hasPrefix(AvisosDeControl.prefijoPago))
        let momento = try #require(Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 10)))
        #expect(aviso.espera == momento.timeIntervalSince(hoy))
        #expect(aviso.cuerpo.contains("Gimnasio Centro"))

        // Al volver a abrir la app no se duplica.
        await AvisosDeControl.programarPagos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.programados.count == 1)
    }

    @Test("El aviso de un pago lleva el importe solo si los avisos pueden llevarlo")
    func pagoConYSinImporte() throws {
        let (contexto, _) = baseDeDatos(pagos: gimnasio)
        let recurrentes = DatosDeControl(contexto: contexto).recurrentes(hoy: hoy)
        let con = try #require(AvisosDeControl.avisosDePagos(recurrentes, hoy: hoy, conImportes: true).first)
        let sin = try #require(AvisosDeControl.avisosDePagos(recurrentes, hoy: hoy, conImportes: false).first)
        #expect(con.cuerpo.contains("€"))
        #expect(!sin.cuerpo.contains("€"))
        #expect(sin.cuerpo.contains("Gimnasio Centro"))
        #expect(con.id == sin.id)
    }

    @Test("Con el bloqueo activado, el aviso de pago programado no lleva importe")
    func pagoProgramadoConBloqueo() async throws {
        let (contexto, _) = baseDeDatos(pagos: gimnasio)
        let ajustesCon = try ajustesConBloqueo()
        let ajustesSin = try ajustesDePrueba()
        let centro = CentroDePrueba()
        await AvisosDeControl.programarPagos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustesCon)
        let aviso = try #require(centro.programados.first)
        #expect(!aviso.cuerpo.contains("€"))

        // Al apagar el bloqueo se vuelve a programar, y el aviso sustituye al anterior con el importe.
        await AvisosDeControl.programarPagos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustesSin)
        #expect(centro.programados.count == 1)
        #expect(centro.programados.first?.cuerpo.contains("€") == true)
    }

    @Test("El aviso de pagos está activado de serie: el permiso se pide cuando hay un primer pago del que avisar")
    func pagosPidenElPermiso() async throws {
        let ajustes = try ajustesDePrueba()
        let sinPagos = CentroDePrueba(permiso: .sinDecidir)
        let (vacio, _) = baseDeDatos()
        await AvisosDeControl.programarPagos(contexto: vacio, hoy: hoy, centro: sinPagos, ajustes: ajustes)
        #expect(sinPagos.preguntas == 0)

        let (contexto, _) = baseDeDatos(pagos: gimnasio)
        let centro = CentroDePrueba(permiso: .sinDecidir)
        await AvisosDeControl.programarPagos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.preguntas == 1)
        #expect(centro.programados.count == 1)

        let denegado = CentroDePrueba(permiso: .sinDecidir, concedeAlPreguntar: false)
        await AvisosDeControl.programarPagos(contexto: contexto, hoy: hoy, centro: denegado, ajustes: ajustes)
        #expect(denegado.preguntas == 1)
        #expect(denegado.programados.isEmpty)
    }

    @Test("Con el aviso de pagos apagado se quitan los programados y no se pregunta nada")
    func pagosApagados() async throws {
        let (contexto, _) = baseDeDatos(pagos: gimnasio)
        let ajustes = try ajustesDePrueba()
        let centro = CentroDePrueba()
        await AvisosDeControl.programarPagos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.programados.count == 1)

        ajustes.set(false, forKey: AvisosDeControl.claveAvisarPagos)
        await AvisosDeControl.programarPagos(contexto: contexto, hoy: hoy, centro: centro, ajustes: ajustes)
        #expect(centro.programados.isEmpty)
        #expect(centro.preguntas == 0)
    }

    // MARK: El recordatorio de la copia

    @Test("El recordatorio de la copia salta a los siete días de la última")
    func recordatorioDeCopia() async {
        let haceTresDias = hoy.addingTimeInterval(-3 * 24 * 3600)
        // Con margen: las fechas llevan fracciones de segundo y la resta no da un número redondo.
        let espera: TimeInterval = Recordatorios.avisoDeCopia(desde: haceTresDias, ahora: hoy).espera ?? 0
        let cuatroDias: TimeInterval = 345_600
        let desvio: TimeInterval = abs(espera - cuatroDias)
        #expect(desvio < 1)
        // Si la copia ya es vieja, salta enseguida.
        #expect(Recordatorios.avisoDeCopia(desde: hoy.addingTimeInterval(-30 * 24 * 3600), ahora: hoy).espera == 60)

        let centro = CentroDePrueba()
        let programado = await Recordatorios.programarCopia(desde: haceTresDias, ahora: hoy, centro: centro)
        #expect(programado)
        #expect(centro.programados.map(\.id) == [Recordatorios.idCopia])
        Recordatorios.cancelarCopia(centro: centro)
        #expect(centro.programados.isEmpty)
    }

    @Test("Si iOS no deja avisar, activar el recordatorio dice que no se ha podido")
    func recordatorioSinPermiso() async {
        let denegado = CentroDePrueba(permiso: .denegado)
        let programado = await Recordatorios.programarCopia(desde: hoy, ahora: hoy, centro: denegado)
        #expect(!programado)
        #expect(denegado.intentos == 0)

        let roto = CentroDePrueba(falla: true)
        let conFallo = await Recordatorios.programarCopia(desde: hoy, ahora: hoy, centro: roto)
        #expect(!conFallo)
        #expect(Avisos.sinPermiso.contains("Ajustes del iPhone"))
    }
}
