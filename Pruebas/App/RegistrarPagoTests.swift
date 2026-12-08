import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Auditoría: un pago en otra moneda entraba como euros y una devolución, como gasto.
/// Aquí, lo que el Atajo le dice al usuario en cada caso.
@MainActor
@Suite("El Atajo de Apple Pay")
struct RegistrarPagoTests {

    private func pago(_ importe: String) -> PagoCapturado {
        CapturaApplePay.procesar(
            importe: importe, comercio: "SUPER LA PLAZA", tarjeta: nil, fecha: .now, cuentas: [], reglas: [])
    }

    private func dialogo(_ importe: String, categoria: String? = nil) -> String {
        let capturado = pago(importe)
        return RegistrarPagoIntent.dialogo(pago: capturado, movimiento: capturado.movimiento, categoria: categoria)
    }

    @Test("Un pago normal dice el importe, el comercio y la categoría")
    func normal() {
        let comercio = pago("12,50 €").movimiento.comercio
        let importe = Formato.dinero(Decimal(125) / 10)
        #expect(dialogo("12,50 €", categoria: "Supermercado") == "Apuntado: \(importe) en \(comercio) (Supermercado)")
        #expect(dialogo("12,50 €") == "Apuntado: \(importe) en \(comercio)")
    }

    @Test("En otra moneda no dice ningún importe en euros y pide ponerlo")
    func otraMoneda() {
        let texto = dialogo("$12.50", categoria: "Supermercado")
        #expect(texto.contains("otra moneda"))
        #expect(texto.contains("Pon el importe en euros"))
        #expect(!texto.contains("12"))
        #expect(!texto.contains("€"))
    }

    @Test("Una devolución se anuncia como devolución, con el importe en positivo")
    func devolucion() {
        let texto = dialogo("-12,50 €")
        #expect(texto.hasPrefix("Apuntada la devolución: \(Formato.dinero(Decimal(125) / 10)) de "))
        #expect(!texto.contains("-"))
        #expect(!texto.contains("\u{2212}"))
    }

    private func dialogoConTarjeta(_ importe: String, tarjeta: String?, cuentas: [Cuenta]) -> String {
        let capturado = CapturaApplePay.procesar(
            importe: importe, comercio: "SUPER LA PLAZA", tarjeta: tarjeta, fecha: .now, cuentas: cuentas, reglas: [])
        return RegistrarPagoIntent.dialogo(pago: capturado, movimiento: capturado.movimiento, categoria: nil)
    }

    @Test("Con una tarjeta que no es de ninguna cuenta, el Atajo lo dice y pide asociarla")
    func tarjetaSinAsociar() {
        let comercio = pago("12,50 €").movimiento.comercio
        let importe = Formato.dinero(Decimal(125) / 10)
        let aviso = "EconoMy no sabe de qué cuenta es esta tarjeta: abre la app para asociarla."
        #expect(RegistrarPagoIntent.avisoDeTarjetaSinAsociar == aviso)

        let texto = dialogoConTarjeta("12,50 €", tarjeta: "Visa Rara", cuentas: [])
        #expect(texto == "Apuntado: \(importe) en \(comercio). \(aviso)")
        // El nombre de la tarjeta no se repite en el diálogo.
        #expect(!texto.contains("Visa Rara"))

        // Combina con los demás casos: acaba con el aviso, con un solo punto entre medias.
        let otra = dialogoConTarjeta("$12.50", tarjeta: "Visa Rara", cuentas: [])
        #expect(otra.hasSuffix("Pon el importe en euros en EconoMy. \(aviso)"))
        let ilegible = dialogoConTarjeta("sin importe", tarjeta: "Visa Rara", cuentas: [])
        #expect(ilegible.hasSuffix("Complétalo en EconoMy. \(aviso)"))
        let devolucion = dialogoConTarjeta("-12,50 €", tarjeta: "Visa Rara", cuentas: [])
        #expect(devolucion.hasPrefix("Apuntada la devolución: ") && devolucion.hasSuffix(". \(aviso)"))
    }

    @Test("Con la tarjeta asociada, o sin tarjeta, el diálogo es el de siempre")
    func tarjetaAsociadaOSinTarjeta() {
        let comercio = pago("12,50 €").movimiento.comercio
        let importe = Formato.dinero(Decimal(125) / 10)
        let cuenta = Cuenta(nombre: "Nómina", fechaSaldoInicial: .now, tarjetas: [Tarjeta(nombre: "Visa Rara")])

        #expect(dialogoConTarjeta("12,50 €", tarjeta: "Visa Rara", cuentas: [cuenta]) == "Apuntado: \(importe) en \(comercio)")
        #expect(dialogoConTarjeta("12,50 €", tarjeta: nil, cuentas: []) == "Apuntado: \(importe) en \(comercio)")
        // Una tarjeta en blanco es no traer tarjeta.
        #expect(dialogoConTarjeta("12,50 €", tarjeta: "  ", cuentas: []) == "Apuntado: \(importe) en \(comercio)")
    }

    @Test("Si el importe no se lee, lo dice")
    func ilegible() {
        #expect(dialogo("sin importe").contains("no he podido leer el importe"))
    }
}
