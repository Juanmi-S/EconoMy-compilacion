import Foundation

/// Los ajustes «de negocio» que la app guarda fuera de la base de datos (en el iPhone) y que
/// viajan en la copia de seguridad: sin ellos, restaurar en otro iPhone dejaría el fondo de
/// emergencia sin cuenta, la cartera sin reparto y Emy con la voz de serie.
///
/// Cada ajuste es opcional: `nil` es «no estaba puesto». No entran los ajustes del aparato
/// (bloqueo, color, recordatorios, precios automáticos, diagnóstico).
public struct AjustesDeLaApp: Equatable, Codable, Sendable {
    /// La cuenta del fondo de emergencia y los meses de gasto que debe cubrir.
    public var fondoCuentaID: UUID?
    public var fondoMeses: Int?
    /// El reparto objetivo de la cartera: tipo de activo (`TipoActivo.rawValue`) → fracción
    /// entre 0 y 1 (0,9 es el 90 %).
    public var repartoObjetivo: [String: Decimal]?
    /// La voz de Emy (`VozEmy.rawValue`).
    public var vozEmy: String?
    /// Las columnas elegidas a mano para cada formato de CSV (la clave es el formato).
    public var mapasDeColumnas: [String: MapaDeColumnas]?
    /// La cuenta recordada para cada número de cuenta o formato de extracto.
    public var cuentasDeExtracto: [String: UUID]?
    /// Las tarjetas por las que se pidió no volver a preguntar.
    public var tarjetasDescartadas: [String]?

    public init(
        fondoCuentaID: UUID? = nil, fondoMeses: Int? = nil, repartoObjetivo: [String: Decimal]? = nil,
        vozEmy: String? = nil, mapasDeColumnas: [String: MapaDeColumnas]? = nil,
        cuentasDeExtracto: [String: UUID]? = nil, tarjetasDescartadas: [String]? = nil
    ) {
        self.fondoCuentaID = fondoCuentaID
        self.fondoMeses = fondoMeses
        self.repartoObjetivo = repartoObjetivo
        self.vozEmy = vozEmy
        self.mapasDeColumnas = mapasDeColumnas
        self.cuentasDeExtracto = cuentasDeExtracto
        self.tarjetasDescartadas = tarjetasDescartadas
    }

    /// Meses que admite el fondo de emergencia (los del selector de la app).
    public static let mesesDelFondo = 1...24
    /// Las columnas de un CSV no pasan de aquí.
    public static let columnaMaxima = 1_000
    /// Lo más largo que puede ser una clave de texto (un formato de CSV son sus cabeceras).
    public static let claveMaxima = 5_000
    /// Lo más que puede traer cada diccionario o lista de ajustes.
    public static let maximoPorAjuste = 100_000

    /// Lo mismo, sin lo que apunta a una cuenta que no está entre `cuentas`: una referencia rota
    /// no sirve de nada. El resto de ajustes se queda igual.
    public func sinReferenciasRotas(cuentas: Set<UUID>) -> AjustesDeLaApp {
        var limpio = self
        if let id = fondoCuentaID, !cuentas.contains(id) { limpio.fondoCuentaID = nil }
        if let recordadas = cuentasDeExtracto {
            limpio.cuentasDeExtracto = recordadas.filter { cuentas.contains($0.value) }
        }
        return limpio
    }

    /// Lo mismo, sin lo que no cabe en lo que la app guarda. Los ajustes no son esenciales: un
    /// ajuste raro (un reparto de 150 %, una firma de CSV enorme) no puede dejar sin restaurar
    /// una copia entera ni atrapar los datos de antes al deshacer, así que `CopiaDeSeguridad.validar`
    /// no los mira y se sanean al aplicarlos. Un reparto al que se le quita un trozo no significa
    /// nada: si algo no cabe, se va entero.
    public func saneados() -> AjustesDeLaApp {
        var limpio = self
        if let meses = fondoMeses, !Self.mesesDelFondo.contains(meses) { limpio.fondoMeses = nil }
        if let reparto = repartoObjetivo {
            // Un poco de margen: un decimal leído de un JSON puede traer un resto minúsculo.
            let tope = Decimal(string: "1.0001") ?? 1
            let cabe = reparto.count <= Self.maximoPorAjuste
                && reparto.allSatisfy { $0.key.count <= Self.claveMaxima && !$0.value.isNaN && $0.value >= 0 && $0.value <= tope }
                && reparto.values.reduce(Decimal(0), +) <= tope
            if !cabe { limpio.repartoObjetivo = nil }
        }
        if let voz = vozEmy, voz.count > 100 { limpio.vozEmy = nil }
        if let mapas = mapasDeColumnas {
            if mapas.count > Self.maximoPorAjuste {
                limpio.mapasDeColumnas = nil
            } else {
                limpio.mapasDeColumnas = mapas.filter { firma, mapa in
                    let columnas = [mapa.fecha, mapa.concepto] + [
                        mapa.fechaValor, mapa.importe, mapa.cargo, mapa.abono, mapa.saldo, mapa.sentido,
                    ].compactMap { $0 }
                    return firma.count <= Self.claveMaxima && columnas.allSatisfy { (0...Self.columnaMaxima).contains($0) }
                }
            }
        }
        if let recordadas = cuentasDeExtracto {
            limpio.cuentasDeExtracto = recordadas.count > Self.maximoPorAjuste
                ? nil : recordadas.filter { $0.key.count <= Self.claveMaxima }
        }
        if let tarjetas = tarjetasDescartadas {
            limpio.tarjetasDescartadas = tarjetas.count > Self.maximoPorAjuste
                ? nil : tarjetas.filter { $0.count <= Self.claveMaxima }
        }
        return limpio
    }
}
