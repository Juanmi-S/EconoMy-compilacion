import AppIntents
import EconoMyCore
import Foundation
import SwiftData

/// Lo llama la automatización «Transacción» de Atajos al pagar con Apple Pay (PRD, CAP-1).
/// Guarda el pago como «por revisar» sin abrir la app.
struct RegistrarPagoIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar pago en EconoMy"
    static let description = IntentDescription(
        "Apunta un pago con Apple Pay. Úsalo en una automatización de Atajos con el disparador Transacción.")
    /// No pide Face ID: la automatización se lanza al pagar, con el iPhone bloqueado, y este
    /// intent solo apunta. No dice ni enseña ninguna cifra que ya estuviera en la app.
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Importe", description: "El importe del pago, por ejemplo 12,50 €")
    var importe: String

    @Parameter(title: "Comercio")
    var comercio: String

    @Parameter(title: "Tarjeta", description: "El nombre de la tarjeta en Cartera, para saber de qué cuenta sale")
    var tarjeta: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard !Almacen.falloAlAbrir else {
            return .result(dialog: "No he podido abrir tus datos. Abre EconoMy para revisarlo.")
        }
        Arranque.atajoEnMarcha()
        let texto = try await Self.registrar(
            importe: importe, comercio: comercio, tarjeta: tarjeta,
            contexto: Almacen.compartido.mainContext, ia: IA.actual)
        return .result(dialog: IntentDialog(stringLiteral: texto))
    }

    /// Apunta el pago y devuelve lo que dice el Atajo. Lo que tarda de principio a fin (TRD:
    /// menos de 5 s), o el error con el que termina, queda en el registro de diagnóstico.
    @MainActor
    static func registrar(
        importe: String, comercio: String, tarjeta: String?, contexto: ModelContext, ia: any ServicioIA,
        limite: Double = 3, registro: Diagnostico = .compartido, ahora: Date = .now,
        centro: any CentroDeAvisos = Avisos.centro,
        guardado: (ModelContext) throws -> Void = { try $0.save() }
    ) async throws -> String {
        let inicio = ContinuousClock.now
        do {
            let texto = try await apuntar(
                importe: importe, comercio: comercio, tarjeta: tarjeta, contexto: contexto, ia: ia,
                limite: limite, registro: registro, ahora: ahora, centro: centro, guardado: guardado)
            registro.tiempo(.atajoApplePay, desde: inicio)
            return texto
        } catch {
            registro.error(.atajoApplePay, error, segundos: Diagnostico.segundos(desde: inicio))
            throw error
        }
    }

    @MainActor
    private static func apuntar(
        importe: String, comercio: String, tarjeta: String?, contexto: ModelContext, ia: any ServicioIA,
        limite: Double, registro: Diagnostico, ahora: Date, centro: any CentroDeAvisos,
        guardado: (ModelContext) throws -> Void
    ) async throws -> String {
        let cuentas = try contexto.fetch(FetchDescriptor<CuentaGuardada>()).map(\.nucleo)
        let reglas = try contexto.fetch(FetchDescriptor<ReglaGuardada>()).map(\.nucleo)

        let pago = CapturaApplePay.procesar(
            importe: importe, comercio: comercio, tarjeta: tarjeta,
            fecha: ahora, cuentas: cuentas, reglas: reglas)
        var movimiento = pago.movimiento

        // Si ninguna regla encaja, la IA tiene 3 segundos; si no responde, se categoriza al abrir la app.
        if movimiento.categoriaID == nil, pago.importeLeido,
           case let (id, origen)? = await Categorizador.categorizar(
               comercio: movimiento.comercio, importe: abs(movimiento.importe),
               contexto: contexto, ia: ia, limite: limite, registro: registro) {
            movimiento.categoriaID = id
            movimiento.origenCategoria = origen
        }

        // Sin ninguna espera entre esta comprobación y el guardado: dos disparos a la vez no
        // pueden pasarla los dos.
        if try hayUnoIgualReciente(movimiento, en: contexto) {
            // Ya estaba apuntado: el Atajo lo dice, para que quien hizo dos pagos de verdad lo sepa.
            return dialogoDeYaApuntado(
                dialogo(pago: pago, movimiento: movimiento, categoria: try nombreDeCategoria(movimiento, contexto)))
        }
        contexto.insert(MovimientoGuardado(movimiento))
        do {
            try guardado(contexto)
        } catch {
            // Sin esto el pago se quedaría pendiente en el contexto de la app y se escribiría con
            // el siguiente guardado de cualquier pantalla, aunque el Atajo haya dicho que falló.
            contexto.rollback()
            throw error
        }
        // Sin pantalla no se pide el permiso de avisos: si falta, el aviso sale al abrir la app.
        await AvisosDeControl.avisarDePresupuestos(contexto: contexto, hoy: ahora, preguntar: false, centro: centro)

        return dialogo(pago: pago, movimiento: movimiento, categoria: try nombreDeCategoria(movimiento, contexto))
    }

    private static func nombreDeCategoria(_ movimiento: Movimiento, _ contexto: ModelContext) throws -> String? {
        try movimiento.categoriaID.flatMap { id in
            try contexto.fetch(FetchDescriptor<CategoriaGuardada>()).first { $0.id == id }?.nombre
        }
    }

    /// Lo que separa dos pagos iguales para que sean dos pagos. La automatización de Atajos a
    /// veces se dispara dos veces por el mismo pago, con unos segundos de diferencia; dos pagos
    /// iguales de verdad (dos cafés) no se hacen con menos de medio minuto entre uno y otro.
    static let ventanaDeDuplicado: TimeInterval = 30

    /// ¿Hay ya un pago de Apple Pay igual (mismo importe, comercio y tarjeta) apuntado dentro de
    /// la ventana? Se compara con la fecha del pago, no con la del reloj, para que no dependa de
    /// cuándo se ejecuta.
    @MainActor
    static func hayUnoIgualReciente(_ pago: Movimiento, en contexto: ModelContext) throws -> Bool {
        let desde = pago.fecha.addingTimeInterval(-ventanaDeDuplicado)
        let hasta = pago.fecha.addingTimeInterval(ventanaDeDuplicado)
        let cercanos = try contexto.fetch(FetchDescriptor<MovimientoGuardado>(
            predicate: #Predicate<MovimientoGuardado> { $0.fecha >= desde && $0.fecha <= hasta }))
        return cercanos.contains { guardado in
            guardado.origen == .applePay && guardado.importe == pago.importe
                && guardado.comercio == pago.comercio && guardado.tarjeta == pago.tarjeta
        }
    }

    /// Lo que dice el Atajo cuando el pago traía una tarjeta que no es de ninguna cuenta. Dice
    /// lo mismo que la hoja «Tarjeta sin asociar» al abrir la app («EconoMy no sabe de qué
    /// cuenta es»), sin el nombre de la tarjeta.
    static let avisoDeTarjetaSinAsociar = "EconoMy no sabe de qué cuenta es esta tarjeta: abre la app para asociarla."

    /// Lo que dice el Atajo al terminar. Si la tarjeta del pago no casó con ninguna cuenta, lo
    /// añade al final, sea cual sea el resto: es cosa aparte de si se leyó el importe o no.
    @MainActor
    static func dialogo(pago: PagoCapturado, movimiento: Movimiento, categoria: String?) -> String {
        let texto = dialogoDelPago(pago: pago, movimiento: movimiento, categoria: categoria)
        // Sin tarjeta no hay nada que asociar: el pago queda sin cuenta, como siempre.
        guard movimiento.tarjeta != nil, !pago.cuentaEncontrada else { return texto }
        let separador = texto.hasSuffix(".") ? " " : ". "
        return texto + separador + avisoDeTarjetaSinAsociar
    }

    /// Lo que dice el Atajo cuando el pago ya estaba apuntado: lo mismo que habría dicho, pero
    /// avisando de que no se ha vuelto a apuntar.
    static func dialogoDeYaApuntado(_ texto: String) -> String {
        let prefijo = "Ya lo tenía apuntado: "
        if texto.hasPrefix("Apuntado: ") { return prefijo + String(texto.dropFirst("Apuntado: ".count)) }
        if texto.hasPrefix("Apuntada la devolución: ") {
            return prefijo + String(texto.dropFirst("Apuntada la devolución: ".count))
        }
        return "Ya lo tenía apuntado. " + texto
    }

    @MainActor
    private static func dialogoDelPago(pago: PagoCapturado, movimiento: Movimiento, categoria: String?) -> String {
        if pago.otraMoneda != nil {
            return "He apuntado el pago en \(movimiento.comercio), pero viene en otra moneda. Pon el importe en euros en EconoMy."
        }
        guard pago.importeLeido else {
            return "He apuntado el pago en \(movimiento.comercio), pero no he podido leer el importe. Complétalo en EconoMy."
        }
        let detalle = categoria.map { " (\($0))" } ?? ""
        if pago.esDevolucion {
            return "Apuntada la devolución: \(Formato.dinero(movimiento.importe)) de \(movimiento.comercio)\(detalle)"
        }
        return "Apuntado: \(Formato.dinero(-movimiento.importe)) en \(movimiento.comercio)\(detalle)"
    }
}
