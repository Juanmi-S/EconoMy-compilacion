import EconoMyCore
import Foundation

/// Los ajustes «de negocio» que viven en `UserDefaults` y viajan en la copia de seguridad
/// (`AjustesDeLaApp`): el fondo de emergencia, el reparto objetivo de la cartera, la voz de Emy,
/// las columnas recordadas de cada banco, la cuenta recordada de cada extracto y las tarjetas
/// descartadas. Los ajustes del aparato (bloqueo, color, recordatorios, precios automáticos,
/// diagnóstico) no entran.
@MainActor
enum AjustesDeNegocio {
    /// Dónde recuerda la importación la cuenta de cada extracto (un JSON `[String: String]`).
    static let claveCuentasDeExtracto = "cuentasDeExtracto"

    /// Lo que hay puesto ahora. Un ajuste sin poner (o que no se puede leer) queda en `nil`.
    static func recoger(de ajustes: UserDefaults = .standard) -> AjustesDeLaApp {
        var reparto: [String: Decimal]?
        if let texto = ajustes.string(forKey: RepartoObjetivo.clave) {
            let leido = RepartoObjetivo.leer(texto)
            if !leido.isEmpty { reparto = Dictionary(uniqueKeysWithValues: leido.map { ($0.key.rawValue, $0.value) }) }
        }
        let mapas = MapasDeColumnas.todos(en: ajustes)
        let tarjetas = ajustes.stringArray(forKey: TarjetasPendientes.claveDescartadas) ?? []
        return AjustesDeLaApp(
            fondoCuentaID: ajustes.string(forKey: FondoGuardado.claveCuenta).flatMap(UUID.init(uuidString:)),
            fondoMeses: ajustes.object(forKey: FondoGuardado.claveMeses) == nil
                ? nil : ajustes.integer(forKey: FondoGuardado.claveMeses),
            repartoObjetivo: reparto,
            vozEmy: ajustes.string(forKey: ServicioEmy.claveVoz),
            mapasDeColumnas: mapas.isEmpty ? nil : mapas,
            cuentasDeExtracto: cuentasDeExtracto(en: ajustes),
            tarjetasDescartadas: tarjetas.isEmpty ? nil : tarjetas)
    }

    /// Deja puestos los ajustes de la copia. Lo que apunta a una cuenta que no está entre las
    /// `cuentas` de la copia se descarta; un ajuste que la copia no trae (`nil`) se quita, como
    /// el resto de datos: tras restaurar, el iPhone queda como el de la copia. Lo que no cabe
    /// (`AjustesDeLaApp.saneados`, la única fuente de las cotas) se descarta también.
    static func aplicar(_ copia: AjustesDeLaApp, cuentas: Set<UUID>, en ajustes: UserDefaults = .standard) {
        let validos = copia.saneados().sinReferenciasRotas(cuentas: cuentas)

        poner(validos.fondoCuentaID?.uuidString, para: FondoGuardado.claveCuenta, en: ajustes)
        poner(validos.fondoMeses, para: FondoGuardado.claveMeses, en: ajustes)

        var reparto: [TipoActivo: Decimal] = [:]
        for (clave, fraccion) in validos.repartoObjetivo ?? [:] {
            if let tipo = TipoActivo(rawValue: clave), fraccion > 0 { reparto[tipo] = fraccion }
        }
        poner(reparto.isEmpty ? nil : RepartoObjetivo.escribir(reparto), para: RepartoObjetivo.clave, en: ajustes)

        var voz: String?
        if let propuesta = validos.vozEmy, let conocida = VozEmy(rawValue: propuesta) { voz = conocida.rawValue }
        poner(voz, para: ServicioEmy.claveVoz, en: ajustes)

        var datosDeMapas: Data?
        if let mapas = validos.mapasDeColumnas, !mapas.isEmpty { datosDeMapas = try? JSONEncoder().encode(mapas) }
        poner(datosDeMapas, para: MapasDeColumnas.clave, en: ajustes)

        var textoDeCuentas: String?
        if let recordadas = validos.cuentasDeExtracto, !recordadas.isEmpty,
           let datos = try? JSONEncoder().encode(recordadas.mapValues(\.uuidString)) {
            textoDeCuentas = String(decoding: datos, as: UTF8.self)
        }
        poner(textoDeCuentas, para: claveCuentasDeExtracto, en: ajustes)

        let tarjetas = validos.tarjetasDescartadas ?? []
        poner(tarjetas.isEmpty ? nil : tarjetas.sorted(), para: TarjetasPendientes.claveDescartadas, en: ajustes)
    }

    private static func poner(_ valor: Any?, para clave: String, en ajustes: UserDefaults) {
        if let valor { ajustes.set(valor, forKey: clave) } else { ajustes.removeObject(forKey: clave) }
    }

    /// Lo recordado por la importación: el texto JSON `{"clave": "uuid"}` pasado a `[clave: UUID]`.
    private static func cuentasDeExtracto(en ajustes: UserDefaults) -> [String: UUID]? {
        guard let texto = ajustes.string(forKey: claveCuentasDeExtracto),
              let recordadas = try? JSONDecoder().decode([String: String].self, from: Data(texto.utf8))
        else { return nil }
        let validas = recordadas.compactMapValues(UUID.init(uuidString:))
        return validas.isEmpty ? nil : validas
    }
}
