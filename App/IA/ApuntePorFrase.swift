import EconoMyCore
import Foundation
import SwiftData

/// Apuntar con una frase («45 € cena con amigos ayer»), desde Siri, Atajos o el formulario.
/// Con Apple Intelligence la entiende el modelo; si no está, no responde a tiempo o no
/// encuentra el importe, la leen las reglas del núcleo (`InterpreteDeApuntes`).
@MainActor
enum ApuntePorFrase {

    /// Lo leído de la frase y quién lo ha leído.
    struct Lectura: Equatable {
        var borrador: BorradorApunte
        /// Lo ha entendido Apple Intelligence (si no, las reglas).
        var conModelo: Bool
    }

    enum Resultado: Equatable {
        case apuntado(Movimiento, conModelo: Bool)
        /// La frase no dice una cifra: no se apunta nada.
        case sinImporte
        /// No se ha podido guardar.
        case noGuardado
    }

    /// Lee la frase. Siempre devuelve algo: si no hay importe, el borrador lo lleva a `nil`.
    static func leer(
        _ texto: String, hoy: Date = .now, categorias: [String], cuentas: [String],
        ia: any ServicioIA, limite: Double = 8
    ) async -> Lectura {
        var delModelo: BorradorApunte?
        if ia.disponible {
            delModelo = await conLimite(segundos: limite, operacion: .interpretarApunte) {
                await ia.interpretarApunte(texto, hoy: hoy, categorias: categorias, cuentas: cuentas)
            }
        }
        let leido = InterpreteDeApuntes.leer(texto, hoy: hoy, cuentas: cuentas)
        // El modelo interpreta, nunca decide cifras: su importe solo vale si es una cifra que
        // está en la frase. Si no, manda el de las reglas (o ninguno, y lo escribe el usuario).
        if var propuesto = delModelo, let importe = propuesto.importe,
           !importesDeLaFrase(texto, hoy: hoy).contains(Dinero.redondear(abs(importe))) {
            propuesto.importe = leido.importe
            delModelo = propuesto
        }
        if let delModelo, delModelo.importe != nil {
            return Lectura(borrador: delModelo, conModelo: true)
        }
        let porReglas = BorradorApunte(
            importe: leido.importe, esIngreso: leido.esIngreso, fecha: leido.fecha, comercio: leido.comercio,
            categoria: nil, cuenta: leido.cuenta)
        // Si ninguno encuentra el importe, vale más lo que entendió el modelo del resto.
        if let delModelo, porReglas.importe == nil {
            return Lectura(borrador: delModelo, conModelo: true)
        }
        return Lectura(borrador: porReglas, conModelo: false)
    }

    /// Todas las cifras que dice la frase, en positivo y redondeadas a céntimos. Cada palabra se lee
    /// con el intérprete de reglas del núcleo (la misma lectura que usa para el importe de la
    /// frase), no con una copia de su lógica.
    static func importesDeLaFrase(_ texto: String, hoy: Date) -> Set<Decimal> {
        var importes: Set<Decimal> = []
        for palabra in texto.split(whereSeparator: \.isWhitespace) {
            if let importe = InterpreteDeApuntes.leer(String(palabra), hoy: hoy).importe {
                importes.insert(Dinero.redondear(abs(importe)))
            }
        }
        return importes
    }

    /// Lee la frase y guarda la transacción, por revisar. La categoría la pone el modelo o, si
    /// no, una regla del usuario; la cuenta, la que diga la frase o la primera.
    static func apuntar(
        _ texto: String, hoy: Date = .now, ia: any ServicioIA, limite: Double = 8, en contexto: ModelContext
    ) async -> Resultado {
        let categorias = contexto.leer(FetchDescriptor<CategoriaGuardada>()).filter { !$0.oculta }
        let cuentas = contexto.leer(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)]))
            .filter { !$0.archivada }

        let lectura = await leer(
            texto, hoy: hoy, categorias: categorias.map(\.nombre), cuentas: cuentas.map(\.nombre), ia: ia, limite: limite)
        let borrador = lectura.borrador
        guard let leido = borrador.importe else { return .sinImporte }
        let importe = Dinero.redondear(abs(leido))
        guard importe > 0, importe <= Cotas.importeMaximo else { return .sinImporte }

        let comercio = borrador.comercio.limpio
        var categoriaID = borrador.categoria.flatMap { nombre in categorias.first { $0.nombre == nombre }?.id }
        var origenCategoria: OrigenCategoria? = categoriaID == nil ? nil : .ia
        if categoriaID == nil, !comercio.isEmpty {
            let reglas = contexto.leer(FetchDescriptor<ReglaGuardada>()).map(\.nucleo)
            categoriaID = MotorDeReglas.regla(para: comercio, en: reglas)?.categoriaID
            origenCategoria = categoriaID == nil ? nil : .regla
        }
        let cuentaID = borrador.cuenta.flatMap { nombre in cuentas.first { $0.nombre == nombre }?.id } ?? cuentas.first?.id

        let movimiento = Movimiento(
            fecha: borrador.fecha,
            importe: borrador.esIngreso ? importe : -importe,
            conceptoOriginal: texto,
            // Una frase que solo dice la cifra se apunta igual, con un nombre que se pueda leer.
            comercio: comercio.isEmpty ? (borrador.esIngreso ? "Ingreso" : "Gasto") : comercio,
            origen: .texto,
            estado: .porRevisar,
            cuentaID: cuentaID,
            categoriaID: categoriaID,
            origenCategoria: origenCategoria)
        contexto.insert(MovimientoGuardado(movimiento))
        guard contexto.guardar() else { return .noGuardado }
        return .apuntado(movimiento, conModelo: lectura.conModelo)
    }

    /// Lo que dice Siri después. `hayModelo`: si Apple Intelligence está disponible.
    static func dialogo(_ resultado: Resultado, hayModelo: Bool) -> String {
        switch resultado {
        case let .apuntado(movimiento, _):
            let tipo = movimiento.importe > 0 ? "ingreso" : "gasto"
            let base = "Apuntado como \(tipo): \(Formato.dinero(abs(movimiento.importe))) en \(movimiento.comercio)."
            return movimiento.categoriaID == nil
                ? base + " Se ha quedado sin categoría: revísalo en EconoMy."
                : base + " Revísalo en EconoMy."
        case .sinImporte:
            return hayModelo
                ? "No he encontrado el importe. Prueba con algo como «45 € cena con amigos ayer»."
                : "No he encontrado el importe. Sin Apple Intelligence tienes que decir la cifra con números, por ejemplo «45 € cena con amigos ayer»."
        case .noGuardado:
            return "No he podido guardarlo. Abre EconoMy y apúntalo desde allí."
        }
    }
}
