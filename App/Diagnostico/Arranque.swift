import Darwin
import EconoMyCore
import Foundation

/// Mide el arranque en frío (TRD: menos de 1 s): desde que iOS crea el proceso de la app hasta
/// que aparece su primera pantalla.
@MainActor
enum Arranque {
    private static var anotado = false
    private static var atajoAntesDeLaPantalla = false

    /// Lo llama la primera pantalla al aparecer. Solo cuenta la primera vez de cada arranque.
    static func primeraPantalla(modo: ModoArranque, ahora: Date = .now, registro: Diagnostico = .compartido) {
        guard !anotado else { return }
        anotado = true
        guard modo == .normal else { return }
        let medido = Self.segundos(
            inicio: inicioDelProceso(), primeraPantalla: ahora, preparadaDeAntemano: preparadaDeAntemano,
            sinPantalla: atajoAntesDeLaPantalla)
        if let medido {
            registro.tiempo(.arranque, segundos: medido)
        }
    }

    /// Lo llama el Atajo de Apple Pay: si iOS ha lanzado la app solo para él, la primera
    /// pantalla llegará cuando el usuario la abra, y eso no es un arranque.
    static func atajoEnMarcha() {
        if !anotado { atajoAntesDeLaPantalla = true }
    }

    /// Los segundos de arranque, o `nil` si esta vez no se pueden medir: iOS preparó la app de
    /// antemano, se lanzó sin pantalla o la cifra no tiene sentido.
    nonisolated static func segundos(
        inicio: Date?, primeraPantalla: Date, preparadaDeAntemano: Bool, sinPantalla: Bool
    ) -> Double? {
        guard let inicio, !preparadaDeAntemano, !sinPantalla else { return nil }
        let segundos = primeraPantalla.timeIntervalSince(inicio)
        return segundos > 0 && segundos < 30 ? segundos : nil
    }

    /// iOS arranca a veces la app por su cuenta, antes de que nadie la abra, para que luego
    /// abra más deprisa. El proceso empezó entonces mucho antes que el arranque que ve el usuario.
    nonisolated static var preparadaDeAntemano: Bool {
        ProcessInfo.processInfo.environment["ActivePrewarm"] == "1"
    }

    /// Cuándo creó el sistema este proceso.
    nonisolated static func inicioDelProceso() -> Date? {
        var datos = kinfo_proc()
        var tamano = MemoryLayout<kinfo_proc>.stride
        var consulta: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&consulta, UInt32(consulta.count), &datos, &tamano, nil, 0) == 0 else { return nil }
        let inicio = datos.kp_proc.p_un.__p_starttime
        guard inicio.tv_sec > 0 else { return nil }
        return Date(timeIntervalSince1970: Double(inicio.tv_sec) + Double(inicio.tv_usec) / 1_000_000)
    }
}
