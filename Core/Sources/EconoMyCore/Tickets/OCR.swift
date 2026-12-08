import Foundation

/// Un trozo de texto reconocido en una foto, con su posición normalizada (0...1).
/// `y` crece hacia arriba, como en Vision.
public struct FragmentoTexto: Sendable {
    public let texto: String
    public let x: Double
    public let yCentro: Double
    public let alto: Double

    public init(texto: String, x: Double, yCentro: Double, alto: Double) {
        self.texto = texto
        self.x = x
        self.yCentro = yCentro
        self.alto = alto
    }
}

public enum ReconstructorDeLineas {

    /// El OCR devuelve por separado "PAN DE MOLDE" (a la izquierda) y "1,45" (a la derecha).
    /// Junta los fragmentos que están a la misma altura, de arriba abajo y de izquierda a derecha,
    /// para que el ticket se pueda leer línea a línea como el de un PDF.
    public static func texto(de fragmentos: [FragmentoTexto]) -> String {
        guard !fragmentos.isEmpty else { return "" }
        let altos = fragmentos.map(\.alto).sorted()
        let tolerancia = altos[altos.count / 2] * 0.5

        var lineas: [[FragmentoTexto]] = []
        for fragmento in fragmentos.sorted(by: { $0.yCentro > $1.yCentro }) {
            if let ultima = lineas.last, let referencia = ultima.first,
               abs(referencia.yCentro - fragmento.yCentro) <= tolerancia {
                lineas[lineas.count - 1].append(fragmento)
            } else {
                lineas.append([fragmento])
            }
        }
        return lineas
            .map { $0.sorted { $0.x < $1.x }.map(\.texto).joined(separator: " ") }
            .joined(separator: "\n")
    }
}

extension LectorDeTickets {

    /// Lo mínimo de cualquier ticket, sin lector propio ni IA: el total, la fecha y la tarjeta.
    /// Sin productos.
    public static func leerBasico(_ texto: String, comercio: String, calendario: Calendar = .madrid) -> Ticket? {
        let lineas = Lineas.de(texto)
        guard let total = total(en: lineas), total > 0 else { return nil }
        let tarjeta = lineas.lazy
            .compactMap { $0.firstMatch(of: /(?:\*{2,}|X{2,})\s*(\d{4})/) }
            .first
            .map { String($0.1) }
        return Ticket(
            comercio: comercio, fecha: Lineas.fecha(en: lineas, calendario: calendario), total: total,
            lineas: [], ultimos4Tarjeta: tarjeta,
            pagoEnEfectivo: lineas.contains { $0.uppercased().hasPrefix("EFECTIVO") })
    }
}

extension LectorDeTickets {

    /// Comienzos de palabra que, junto a «TOTAL», dicen que la línea no es lo que se pagó: lo
    /// entregado en efectivo, el cambio, lo ahorrado, los impuestos o el número de artículos.
    private static let noEsElTotal = [
        "subtotal", "entrega", "efectivo", "cambio", "devol", "devuelt", "ahorr", "ventaja", "descuento",
        "dto", "punto", "iva", "impuesto", "base", "cuota", "articulo", "unidad",
        // Lo que el cliente entregó o recibió, no lo que costó: «TOTAL RECIBIDO», «TOTAL CLIENTE»,
        // «TOTAL TENDIDO», «TOTAL VUELTA», «TOTAL DESCONTADO». «Recibid» y no «recib»: «TOTAL
        // RECIBO 12,50» sí es el total.
        "recibid", "client", "tendid", "vuelta", "descont",
    ]

    /// Frases que, junto a «TOTAL», hablan de con qué se pagó y no de cuánto: «TOTAL PAGADO CON
    /// TARJETA». Sueltas, «pagado» y «tarjeta» sí pueden acompañar al total («TOTAL PAGADO 12,50»).
    /// Con efectivo es lo entregado y nunca vale. Con «tarjeta» lo pagado es lo que costó: vale,
    /// pero solo si no hay otra línea de total (con parte en tarjeta y parte en efectivo, el
    /// total es la otra).
    private static let frasesQueNoSonElTotal = ["pagado con", "pago con", "abonado con", "cobrado con", "entregado con"]

    /// El total de un ticket cualquiera: el importe más alto de las líneas que dicen «TOTAL A
    /// PAGAR»; si no hay ninguna, de las que dicen «TOTAL» sin hablar de otra cosa; y si tampoco,
    /// de las que dicen cuánto se pagó con tarjeta («TOTAL PAGADO CON TARJETA 12,50»).
    /// Con «TOTAL 12,50» y «TOTAL ENTREGADO 20,00», el total es 12,50.
    static func total(en lineas: [String]) -> Decimal? {
        var delTotal: [String] = []
        var conTarjeta: [String] = []
        for linea in lineas.map({ Texto.plegado($0) }) where linea.contains("total") {
            // «TOTAL (IVA INCLUIDO)» sí es el total.
            let palabras = linea.replacingOccurrences(of: "iva incl", with: "incl")
                .split { !$0.isLetter }
            guard !palabras.contains(where: { palabra in noEsElTotal.contains { palabra.hasPrefix($0) } }) else { continue }
            if !frasesQueNoSonElTotal.contains(where: { linea.contains($0) }) {
                delTotal.append(linea)
            } else if linea.contains("tarjeta") {
                conTarjeta.append(linea)
            }
        }
        let aPagar = delTotal.filter { $0.contains("a pagar") }
        return (!aPagar.isEmpty ? aPagar : !delTotal.isEmpty ? delTotal : conTarjeta)
            .flatMap { Lineas.importes(en: $0) }
            .max()
    }
}

/// Un ticket guardado y el movimiento al que pertenece, para la copia de seguridad.
public struct TicketAdjunto: Codable, Equatable, Sendable {
    public var id: UUID
    public var movimientoID: UUID?
    public var ticket: Ticket
    public var creadoEn: Date

    public init(id: UUID = UUID(), movimientoID: UUID?, ticket: Ticket, creadoEn: Date = Date()) {
        self.id = id
        self.movimientoID = movimientoID
        self.ticket = ticket
        self.creadoEn = creadoEn
    }
}
