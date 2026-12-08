import Foundation

/// Lee el texto de un ticket (extraído de un PDF o por OCR) y reconoce el comercio.
/// Mercadona y Carrefour tienen lector propio y exacto; para el resto devuelve nil
/// y la app recurre a Apple Intelligence.
public enum LectorDeTickets {
    public static func leer(_ texto: String, calendario: Calendar = .madrid) -> Ticket? {
        LectorTicketMercadona.leer(texto, calendario: calendario)
            ?? LectorTicketCarrefour.leer(texto, calendario: calendario)
    }
}

/// Formato del ticket digital de Mercadona (PDF por correo):
///
///     Cnt. Descripción P. Unit Importe
///     1 PAN DE MOLDE 1,45
///     2 YOGUR NATURAL 0,70 1,40
///     1 PLATANO
///     0,816 kg 2,25 €/kg 1,84
///     TOTAL (€) 4,69
///     TARJ. BANCARIA: **** **** **** 1234
public enum LectorTicketMercadona {

    public static func leer(_ texto: String, calendario: Calendar = .madrid) -> Ticket? {
        let lineas = Lineas.de(texto)
        guard lineas.contains(where: { $0.uppercased().contains("MERCADONA") }) else { return nil }

        var productos: [LineaTicket] = []
        var total: Decimal?
        var enProductos = false
        var pendiente: String?

        for linea in lineas {
            let mayusculas = linea.uppercased()
            if mayusculas.hasPrefix("CNT") {
                enProductos = true
                continue
            }
            if mayusculas.hasPrefix("TOTAL") {
                if total == nil, let importe = Lineas.importes(en: linea).last { total = importe }
                enProductos = false
                continue
            }
            guard enProductos else { continue }

            // Producto a peso: la línea de la descripción viene sin precio y la siguiente trae el peso.
            if let descripcion = pendiente,
               let peso = linea.firstMatch(of: /(\d+,\d{3})\s*kg/),
               let importe = Lineas.importes(en: linea).last {
                let precioKilo = linea.firstMatch(of: /(\d+,\d{2})\s*€\/kg/).flatMap { Lineas.numero(String($0.1)) }
                productos.append(LineaTicket(
                    descripcion: descripcion, cantidad: Lineas.numero(String(peso.1)) ?? 1, unidad: .kilos,
                    precioUnitario: precioKilo, importe: importe))
                pendiente = nil
                continue
            }
            if let m = linea.wholeMatch(of: /(\d+)\s+(.+?)\s+(\d+,\d{2})\s+(-?\d+,\d{2})/),
               let cantidad = Int(m.1), cantidad > 1,
               let importe = Lineas.numero(String(m.4)) {
                productos.append(LineaTicket(
                    descripcion: String(m.2), cantidad: Decimal(cantidad),
                    precioUnitario: Lineas.numero(String(m.3)), importe: importe))
                pendiente = nil
            } else if let m = linea.wholeMatch(of: /(\d+)\s+(.+?)\s+(-?\d+,\d{2})/),
                      let importe = Lineas.numero(String(m.3)) {
                productos.append(LineaTicket(
                    descripcion: String(m.2), cantidad: Decimal(Int(m.1) ?? 1), importe: importe))
                pendiente = nil
            } else if let m = linea.wholeMatch(of: /\d+\s+(.+)/) {
                pendiente = String(m.1)
            }
        }

        guard let total, !productos.isEmpty else { return nil }
        let tarjeta = lineas
            .first { $0.uppercased().contains("TARJ") && $0.contains("*") }
            .flatMap { $0.firstMatch(of: /(\d{4})\s*$/) }
            .map { String($0.1) }

        return Ticket(
            comercio: "Mercadona",
            fecha: Lineas.fecha(en: lineas, calendario: calendario),
            total: total,
            lineas: productos,
            ultimos4Tarjeta: tarjeta,
            pagoEnEfectivo: lineas.contains { $0.uppercased().hasPrefix("EFECTIVO") })
    }
}

/// Formato del ticket de Carrefour (PDF desde la app):
///
///     PAN DE MOLDE 1,45
///     REFRESCO LATA
///      3 x ( 0,80 ) 2,40
///     CHAMPU 4A01
///      3 x ( 4,00 ) 12,00
///      1 3x2 EN EL MÁS BA 4A01 -4,00     ← descuento del producto con el código 4A01
///     SUBTOTAL 11,85
///     DTO. CUPON 3X40 EUR -3,00          ← descuento de todo el ticket
///     7 ART. TOTAL A PAGAR : 8,85
///     PAN: 400000XXXXXX1234 00
public enum LectorTicketCarrefour {

    public static func leer(_ texto: String, calendario: Calendar = .madrid) -> Ticket? {
        let lineas = Lineas.de(texto)
        guard lineas.contains(where: { $0.uppercased().contains("CARREFOUR") }) else { return nil }

        enum Fase { case cabecera, productos, descuentos, fin }
        var fase = Fase.cabecera
        var productos: [(linea: LineaTicket, codigo: String?)] = []
        var pendiente: (descripcion: String, codigo: String?)?
        var total: Decimal?
        var descuentos = Decimal(0)

        for linea in lineas {
            let mayusculas = linea.uppercased()
            switch fase {
            case .cabecera:
                // La cabecera termina en una línea hecha solo de asteriscos.
                if linea.count > 3 && linea.allSatisfy({ $0 == "*" }) { fase = .productos }

            case .productos:
                if mayusculas.hasPrefix("SUBTOTAL") {
                    fase = .descuentos
                    continue
                }
                if linea.allSatisfy({ $0 == "=" }) { continue }

                if let m = linea.wholeMatch(of: /(\d+)\s*x\s*\(\s*(\d+,\d{2})\s*\)\s+(-?\d+,\d{2})/),
                   let anterior = pendiente, let importe = Lineas.numero(String(m.3)) {
                    productos.append((LineaTicket(
                        descripcion: anterior.descripcion, cantidad: Decimal(Int(m.1) ?? 1),
                        precioUnitario: Lineas.numero(String(m.2)), importe: importe), anterior.codigo))
                    pendiente = nil
                } else if let anterior = pendiente,
                          let peso = linea.firstMatch(of: /(\d+,\d{3})\s*[kK][gG]/),
                          let importe = Lineas.importes(en: linea).last {
                    productos.append((LineaTicket(
                        descripcion: anterior.descripcion, cantidad: Lineas.numero(String(peso.1)) ?? 1,
                        unidad: .kilos, importe: importe), anterior.codigo))
                    pendiente = nil
                } else if let m = linea.wholeMatch(of: /(.+?)\s+(-?\d+,\d{2})/),
                          let importe = Lineas.numero(String(m.2)) {
                    let (descripcion, codigo) = separarCodigos(String(m.1))
                    if importe < 0 {
                        // Descuento de un producto: se resta del último con el mismo código de promoción.
                        let indice = productos.lastIndex { codigo != nil && $0.codigo == codigo } ?? productos.indices.last
                        if let indice { productos[indice].linea.importe += importe }
                    } else {
                        productos.append((LineaTicket(descripcion: descripcion, importe: importe), codigo))
                    }
                    pendiente = nil
                } else {
                    pendiente = separarCodigos(linea)
                }

            case .descuentos:
                if mayusculas.contains("TOTAL A PAGAR") {
                    total = Lineas.importes(en: linea).last
                    fase = .fin
                } else if mayusculas.hasPrefix("DTO"), let importe = Lineas.importes(en: linea).last, importe < 0 {
                    descuentos += importe
                }

            case .fin:
                break
            }
        }

        guard let total, !productos.isEmpty else { return nil }
        let tarjeta = lineas.lazy.compactMap { $0.firstMatch(of: /PAN:\s*\d*X+(\d{4})/) }.first.map { String($0.1) }

        return Ticket(
            comercio: "Carrefour",
            fecha: Lineas.fecha(en: lineas, calendario: calendario),
            total: total,
            lineas: productos.map(\.linea),
            descuentosGlobales: descuentos,
            ultimos4Tarjeta: tarjeta,
            pagoEnEfectivo: lineas.contains { $0.uppercased().hasPrefix("EFECTIVO") })
    }

    /// Quita del final de la descripción los códigos de promoción ("4L07", "P26", "3x2D")
    /// y devuelve el código de grupo (el de tipo "4L07"), que enlaza el producto con su descuento.
    static func separarCodigos(_ texto: String) -> (descripcion: String, codigo: String?) {
        var palabras = texto.split(whereSeparator: \.isWhitespace).map(String.init)
        var codigo: String?
        while let ultima = palabras.last, palabras.count > 1 {
            if ultima.wholeMatch(of: /\d[A-Z]\d{2}/) != nil {
                codigo = codigo ?? ultima
            } else if ultima.wholeMatch(of: /P\d+/) == nil && ultima.wholeMatch(of: /\d+[xX]\d+[A-Z]?/) == nil {
                break
            }
            palabras.removeLast()
        }
        return (palabras.joined(separator: " "), codigo)
    }
}

/// Utilidades comunes para leer tickets línea a línea.
enum Lineas {

    static func de(_ texto: String) -> [String] {
        texto
            .components(separatedBy: .newlines)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
    }

    /// "1,90" → 1.90; "-7,25" → -7.25; "1.299,00" → 1299. Con coma decimal, los puntos son de miles
    /// (los tickets de supermercado no los llevan, pero los de una tienda de electrónica sí).
    static func numero(_ texto: String) -> Decimal? {
        let sinMiles = texto.contains(",") ? texto.replacingOccurrences(of: ".", with: "") : texto
        guard texto.count <= Cotas.cifrasMaximas,
              let valor = Decimal(string: sinMiles.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")),
              Cotas.admite(importe: valor)
        else { return nil }
        return valor
    }

    /// Todos los importes con dos decimales que aparecen en una línea, en orden.
    static func importes(en linea: String) -> [Decimal] {
        linea.matches(of: /-?\d{1,3}(?:\.\d{3})+,\d{2}(?!\d)|-?\d+,\d{2}(?!\d)/).compactMap { numero(String($0.output)) }
    }

    /// La primera fecha con hora del ticket: "27/11/2026 18:02", "30-10-2026 17:44" o "30/10/26 17:44".
    /// Una fecha imposible («99/99/9999 99:99», lo que da un escaneo malo) no cuenta: se sigue buscando.
    static func fecha(en lineas: [String], calendario: Calendar) -> Date? {
        for linea in lineas {
            for m in linea.matches(of: /(\d{2})[\/-](\d{2})[\/-](\d{2,4})\s+(\d{2}):(\d{2})/) {
                guard var año = Int(m.3), let mes = Int(m.2), let dia = Int(m.1),
                      let hora = Int(m.4), let minuto = Int(m.5) else { continue }
                if año < 100 { año += 2000 }
                if let fecha = Cotas.fecha(
                    año: año, mes: mes, dia: dia, hora: hora, minuto: minuto, calendario: calendario) {
                    return fecha
                }
            }
        }
        return nil
    }
}
