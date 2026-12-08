import EconoMyCore
import Foundation
import FoundationModels

extension Validador {
    static func ticket(_ generado: TicketGenerado) -> Ticket? {
        guard let total = LectorDeImportes.decimal(desde: generado.total).map({ Dinero.redondear(abs($0)) }), total > 0 else {
            return nil
        }
        // Una fecha fuera de los años admitidos (el modelo a veces devuelve 0001-01-01) es una fecha
        // mal leída: queda sin fecha, porque la copia de seguridad la rechazaría al restaurar.
        var fecha: Date? = Formato.desdeISO(generado.fecha)
        if let leida = fecha, !Cotas.admite(fecha: leida) { fecha = nil }
        let hora = generado.hora.split(separator: ":").compactMap { Int($0) }
        if let dia = fecha, hora.count == 2 {
            fecha = Calendar.madrid.date(bySettingHour: hora[0], minute: hora[1], second: 0, of: dia) ?? dia
        }
        let lineas = generado.productos.compactMap { producto -> LineaTicket? in
            guard !producto.descripcion.limpio.isEmpty,
                  let importe = LectorDeImportes.decimal(desde: producto.importe) else { return nil }
            return LineaTicket(descripcion: producto.descripcion.limpio.uppercased(), importe: Dinero.redondear(importe))
        }
        let digitos = generado.tarjeta.filter(\.isNumber)
        return Ticket(
            comercio: NormalizadorDeComercios.limpiar(generado.comercio),
            fecha: fecha,
            total: total,
            lineas: lineas,
            ultimos4Tarjeta: digitos.count == 4 ? digitos : nil)
    }
}

/// Lo que devuelve el modelo pasa siempre por aquí antes de usarse.
enum Validador {
    static func borrador(_ generado: ApunteGenerado, hoy: Date, categorias: [String], cuentas: [String]) -> BorradorApunte {
        var fecha: Date = Formato.desdeISO(generado.fecha) ?? hoy
        // Ni en el futuro ni fuera de los años que la copia de seguridad admite: cae a hoy.
        if fecha > hoy || !Cotas.admite(fecha: fecha) { fecha = hoy }
        let importe = LectorDeImportes.decimal(desde: generado.importe).map { Dinero.redondear(abs($0)) }
        return BorradorApunte(
            importe: (importe ?? 0) > 0 ? importe : nil,
            esIngreso: generado.esIngreso,
            fecha: fecha,
            comercio: generado.comercio.limpio,
            categoria: elegir(generado.categoria, de: categorias),
            cuenta: elegir(generado.cuenta, de: cuentas))
    }

    /// La opción de la lista que coincide sin distinguir mayúsculas ni tildes.
    static func elegir(_ texto: String, de opciones: [String]) -> String? {
        let clave = texto.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Formato.es).limpio
        guard !clave.isEmpty else { return nil }
        return opciones.first {
            $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Formato.es).limpio == clave
        }
    }
}

// MARK: - Simulado
