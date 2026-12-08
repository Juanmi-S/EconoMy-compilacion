import EconoMyCore
import Foundation
import SwiftData

/// Los pasos del primer arranque, en el orden del Flujo: bienvenida, Face ID, cuentas,
/// tarjetas, categorías, Apple Intelligence, copia de seguridad y el Atajo de Apple Pay.
/// Al terminar el último se entra en Inicio.
enum PasoDeConfiguracion: Int, CaseIterable, Sendable {
    case bienvenida, seguridad, cuentas, tarjetas, categorias, inteligencia, copia, atajo

    var siguiente: PasoDeConfiguracion? { Self(rawValue: rawValue + 1) }
    var anterior: PasoDeConfiguracion? { Self(rawValue: rawValue - 1) }

    var titulo: String {
        switch self {
        case .bienvenida: "EconoMy"
        case .seguridad: "Face ID"
        case .cuentas: "Tus cuentas"
        case .tarjetas: "Tus tarjetas"
        case .categorias: "Categorías"
        case .inteligencia: "Apple Intelligence"
        case .copia: "Copia de seguridad"
        case .atajo: "Apple Pay automático"
        }
    }

    /// «Paso 2 de 7». La bienvenida no cuenta: es la portada.
    var lugar: String? {
        self == .bienvenida ? nil : "Paso \(rawValue) de \(Self.allCases.count - 1)"
    }
}

/// Lo que decide la configuración inicial, fuera de la pantalla para poder probarlo.
@MainActor
enum ConfiguracionInicial {
    /// Hay al menos una cuenta, todas con nombre y con un saldo que se entiende (o vacío: cero).
    static func sonValidas(_ cuentas: [CuentaPropuesta]) -> Bool {
        let incluidas = cuentas.filter(\.incluir)
        return !incluidas.isEmpty && incluidas.allSatisfy { cuenta in
            !cuenta.nombre.limpio.isEmpty
                && (cuenta.saldo.limpio.isEmpty || LectorDeImportes.tecleado(cuenta.saldo) != nil)
        }
    }

    /// Las cuentas que pueden tener tarjeta: las que se van a usar y no son el efectivo.
    static func conTarjeta(_ cuentas: [CuentaPropuesta]) -> [CuentaPropuesta] {
        cuentas.filter { $0.incluir && $0.tipo != .efectivo }
    }

    /// Los últimos dígitos, si se escriben, son cuatro: con dos o tres no se reconoce ningún ticket.
    static func tarjetasValidas(_ cuentas: [CuentaPropuesta]) -> Bool {
        conTarjeta(cuentas).allSatisfy { cuenta in
            let digitos = cuenta.ultimos4.filter(\.isNumber).count
            return digitos == 0 || digitos == 4
        }
    }

    /// Las cuentas tal como se guardan: cada saldo, con el instante al que se refiere (ahora
    /// mismo si se fecha hoy; el cierre de su día si es de otro día).
    static func cuentas(de propuestas: [CuentaPropuesta], ahora: Date) -> [Cuenta] {
        propuestas.filter(\.incluir).map { propuesta in
            let esEfectivo = propuesta.tipo == .efectivo
            let tarjeta = Tarjeta(
                nombre: propuesta.tarjeta.limpio,
                ultimos4: String(propuesta.ultimos4.filter(\.isNumber).prefix(4)))
            let tieneTarjeta = !esEfectivo && (!tarjeta.nombre.isEmpty || !tarjeta.ultimos4.isEmpty)
            return Cuenta(
                nombre: propuesta.nombre.limpio,
                entidad: esEfectivo ? "" : propuesta.entidad.limpio,
                tipo: propuesta.tipo,
                saldoInicial: Dinero.redondear(LectorDeImportes.tecleado(propuesta.saldo) ?? 0),
                fechaSaldoInicial: Saldos.instanteDelSaldo(elDia: propuesta.fechaSaldo, ahora: ahora),
                tarjetas: tieneTarjeta ? [tarjeta] : [])
        }
    }

    /// Las categorías de partida, con las que el usuario no quiere ver ya ocultas.
    static func categorias(_ iniciales: [Categoria], ocultas: Set<UUID>) -> [Categoria] {
        iniciales.map { categoria in
            var categoria = categoria
            categoria.oculta = ocultas.contains(categoria.id)
            return categoria
        }
    }

    /// Queda a la vista al menos una categoría de gastos y una de ingresos: sin ellas no
    /// habría dónde clasificar nada.
    static func quedanCategorias(_ iniciales: [Categoria], ocultas: Set<UUID>) -> Bool {
        let visibles = iniciales.filter { !ocultas.contains($0.id) }
        return visibles.contains { $0.grupo == .ingresos } && visibles.contains { $0.grupo != .ingresos }
    }

    /// Guarda las cuentas y las categorías. Si ya había categorías (una copia restaurada a
    /// medias, por ejemplo) no se duplican. Devuelve si se ha guardado.
    @discardableResult
    static func crear(
        cuentas propuestas: [CuentaPropuesta], categorias iniciales: [Categoria], ocultas: Set<UUID>,
        ahora: Date, en contexto: ModelContext
    ) -> Bool {
        for (orden, cuenta) in cuentas(de: propuestas, ahora: ahora).enumerated() {
            contexto.insert(CuentaGuardada(cuenta, orden: orden))
        }
        if contexto.contar(FetchDescriptor<CategoriaGuardada>()) == 0 {
            for categoria in categorias(iniciales, ocultas: ocultas) {
                contexto.insert(CategoriaGuardada(categoria))
            }
        }
        return contexto.guardar()
    }
}
