import EconoMyCore
import Foundation
import SwiftData

/// Avisos del hito 3: presupuestos al llegar al 80 % y al 100 % (PRD, PRE-2) y pagos
/// recurrentes dos días antes de cobrarse (PRD, CAP-5).
@MainActor
enum AvisosDeControl {
    /// Avisos de presupuesto ya enviados (JSON), para no repetirlos en el mismo mes.
    nonisolated private static let claveEnviados = "avisosDePresupuestoEnviados"
    /// Si el usuario quiere el aviso antes de cada pago recurrente.
    nonisolated static let claveAvisarPagos = "avisarPagosRecurrentes"
    nonisolated static let prefijoPago = "pago-recurrente-"
    nonisolated static let diasAntesDelPago = 2

    // MARK: Presupuestos

    /// Lo que hay que avisar ahora de los presupuestos de este mes, con su texto.
    private struct Revision {
        let enviados: Set<AvisoPresupuesto>
        let pendientes: AvisosPendientes
        let avisos: [(aviso: AvisoPresupuesto, texto: String)]
    }

    private static func revision(contexto: ModelContext, hoy: Date, ajustes: UserDefaults) -> Revision? {
        let guardados = contexto.leer(FetchDescriptor<PresupuestoGuardado>())
        guard !guardados.isEmpty else { return nil }
        let datos = DatosDeControl(contexto: contexto)
        let mes = Mes(contiene: hoy)
        let estados = Presupuestos.estado(
            de: guardados.map(\.nucleo), mes: mes, movimientos: datos.personales,
            categorias: datos.categorias, hoy: hoy)

        // Solo hace falta recordar este mes y el anterior.
        let enviados = leerEnviados(ajustes).filter { $0.mes >= mes.anterior }
        let pendientes = Presupuestos.avisos(para: estados, yaEnviados: enviados)
        let avisos = pendientes.notificar.compactMap { aviso -> (aviso: AvisoPresupuesto, texto: String)? in
            guard let estado = estados.first(where: { $0.presupuesto.categoriaID == aviso.categoriaID }),
                  let categoria = datos.categorias.first(where: { $0.id == aviso.categoriaID })
            else { return nil }
            let texto = Presupuestos.texto(
                de: aviso, estado: estado, categoria: categoria.nombre, conImportes: Avisos.conImportes(ajustes))
            return (aviso, texto)
        }
        return Revision(enviados: enviados, pendientes: pendientes, avisos: avisos)
    }

    /// Mira los presupuestos de este mes y avisa de los que acaban de llegar al 80 % o al
    /// 100 %. Un aviso solo se da por enviado si iOS lo ha aceptado: sin permiso, o si falla,
    /// se vuelve a intentar la próxima vez. Con `preguntar` a `false` (un Atajo, sin pantalla)
    /// no se pide el permiso.
    static func avisarDePresupuestos(
        contexto: ModelContext, hoy: Date = .now, preguntar: Bool = true,
        centro: any CentroDeAvisos = Avisos.centro, ajustes: UserDefaults = .standard
    ) async {
        guard let revision = revision(contexto: contexto, hoy: hoy, ajustes: ajustes) else { return }
        guard !revision.avisos.isEmpty else {
            guardarEnviados(revision.enviados, ajustes)
            return
        }
        var entregados: Set<UUID> = []
        if await centro.puedeAvisar(preguntando: preguntar) {
            for (aviso, texto) in revision.avisos {
                let id = "presupuesto-\(aviso.categoriaID.uuidString)-\(aviso.mes.año)-\(aviso.mes.numero)-\(aviso.umbral)"
                do {
                    try await centro.programar(Aviso(id: id, cuerpo: texto))
                    entregados.insert(aviso.categoriaID)
                } catch {
                    Diagnostico.compartido.error(.avisos, error)
                }
            }
        }
        // Mientras se esperaba a iOS han podido cambiar los enviados (otro aviso, un límite
        // nuevo): se parte de lo que hay ahora.
        let mes = Mes(contiene: hoy)
        var enviados = leerEnviados(ajustes).filter { $0.mes >= mes.anterior }
        enviados.formUnion(revision.pendientes.marcar.filter { entregados.contains($0.categoriaID) })
        guardarEnviados(enviados, ajustes)
    }

    /// Lo mismo, desde una pantalla que no puede esperar: tras guardar un gasto.
    static func revisarPresupuestos(contexto: ModelContext) {
        Task { await avisarDePresupuestos(contexto: contexto) }
    }

    /// Da por avisado lo que ya se ha alcanzado, sin avisar: al crear o cambiar un presupuesto
    /// no se avisa de lo que se está viendo en pantalla.
    static func darPorAvisado(contexto: ModelContext, hoy: Date = .now, ajustes: UserDefaults = .standard) {
        guard let revision = revision(contexto: contexto, hoy: hoy, ajustes: ajustes) else { return }
        guardarEnviados(revision.enviados.union(revision.pendientes.marcar), ajustes)
    }

    /// Olvida los avisos de este mes de una categoría, cuando cambia su límite o se quita.
    static func olvidarAvisos(de categoriaID: UUID, hoy: Date = .now, ajustes: UserDefaults = .standard) {
        let mes = Mes(contiene: hoy)
        guardarEnviados(leerEnviados(ajustes).filter { !($0.categoriaID == categoriaID && $0.mes == mes) }, ajustes)
    }

    /// Los avisos de presupuesto que constan como enviados.
    static func leerEnviados(_ ajustes: UserDefaults = .standard) -> Set<AvisoPresupuesto> {
        guard let datos = ajustes.data(forKey: claveEnviados),
              let lista = try? JSONDecoder().decode([AvisoPresupuesto].self, from: datos)
        else { return [] }
        return Set(lista)
    }

    private static func guardarEnviados(_ avisos: Set<AvisoPresupuesto>, _ ajustes: UserDefaults) {
        if let datos = try? JSONEncoder().encode(Array(avisos)) {
            ajustes.set(datos, forKey: claveEnviados)
        }
    }

    // MARK: Pagos recurrentes

    /// El aviso de cada pago recurrente que se cobra en las próximas cinco semanas: dos días
    /// antes, a las 10:00.
    static func avisosDePagos(_ recurrentes: [Recurrente], hoy: Date, conImportes: Bool) -> [Aviso] {
        let calendario = Calendar.madrid
        let limite = hoy.addingTimeInterval(35 * 24 * 3600)
        return recurrentes.filter { !$0.esIngreso }.compactMap { pago in
            guard let dia = calendario.date(
                    byAdding: .day, value: -diasAntesDelPago, to: calendario.startOfDay(for: pago.proximaFecha)),
                  let momento = calendario.date(bySettingHour: 10, minute: 0, second: 0, of: dia),
                  momento > hoy, momento < limite
            else { return nil }
            return Aviso(
                id: prefijoPago + pago.id,
                cuerpo: DetectorDeRecurrentes.textoAviso(pago, diasAntes: diasAntesDelPago, conImporte: conImportes),
                espera: momento.timeIntervalSince(hoy))
        }
    }

    /// Vuelve a programar el aviso de cada pago recurrente. Se llama al abrir la app. El
    /// aviso está activado de serie, así que el permiso se pide aquí, la primera vez que hay
    /// un pago del que avisar.
    static func programarPagos(
        contexto: ModelContext, hoy: Date = .now,
        centro: any CentroDeAvisos = Avisos.centro, ajustes: UserDefaults = .standard
    ) async {
        let anteriores = await centro.pendientes().filter { $0.hasPrefix(prefijoPago) }
        centro.cancelar(anteriores)

        let avisar = ajustes.object(forKey: claveAvisarPagos) as? Bool ?? true
        guard avisar else { return }

        let recurrentes = DatosDeControl(contexto: contexto).recurrentes(hoy: hoy)
        let avisos = avisosDePagos(recurrentes, hoy: hoy, conImportes: Avisos.conImportes(ajustes))
        guard !avisos.isEmpty, await centro.puedeAvisar() else { return }
        for aviso in avisos {
            try? await centro.programar(aviso)
        }
    }
}
