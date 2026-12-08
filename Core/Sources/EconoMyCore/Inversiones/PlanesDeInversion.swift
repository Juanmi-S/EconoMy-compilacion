import Foundation

/// Las compras que crean los planes y los planes con su fecha de generación al día.
public struct GeneracionDePlanes: Equatable, Sendable {
    public let operaciones: [Operacion]
    public let planes: [PlanDeInversion]
}

/// Los planes de inversión apuntan solos sus aportaciones (PRD, INV-2): en cada fecha del plan
/// se crea una compra pendiente, que luego se confirma con la cantidad y el precio reales.
public enum PlanesDeInversion {

    /// Las fechas de aportación del plan después de `desde` (sin incluirlo) y hasta `hasta`
    /// (incluido), a mediodía.
    public static func fechas(
        de plan: PlanDeInversion, despuesDe desde: Date?, hasta: Date, calendario: Calendar = .madrid
    ) -> [Date] {
        let primerDia = calendario.startOfDay(for: plan.inicio)
        let ultimoDia = calendario.startOfDay(for: hasta)
        let limiteInferior = desde.map { calendario.startOfDay(for: $0) }
        var resultado: [Date] = []

        func añadir(_ dia: Date) {
            if let limiteInferior, dia <= limiteInferior { return }
            if let mediodia = calendario.date(byAdding: .hour, value: 12, to: dia) { resultado.append(mediodia) }
        }

        switch plan.periodicidad {
        case .semanal, .quincenal:
            let paso = plan.periodicidad == .semanal ? 7 : 14
            var dia = primerDia
            while dia <= ultimoDia, resultado.count < 1_000 {
                añadir(dia)
                guard let siguiente = calendario.date(byAdding: .day, value: paso, to: dia) else { break }
                dia = siguiente
            }
        case .mensual, .trimestral:
            let paso = plan.periodicidad == .mensual ? 1 : 3
            var mes = Mes(contiene: primerDia, calendario: calendario)
            var vueltas = 0
            while vueltas < 1_000 {
                vueltas += 1
                let dia = diaDelPlan(plan.dia, en: mes, calendario: calendario)
                if dia > ultimoDia { break }
                if dia >= primerDia { añadir(dia) }
                mes = mes.desplazado(paso)
            }
        }
        return resultado
    }

    /// Crea las compras pendientes de los planes activos hasta hoy. Cada fecha se genera una
    /// sola vez: si el usuario borra una aportación (no se hizo), no vuelve a aparecer.
    ///
    /// Un plan en pausa no crea nada, y sus fechas se dan por pasadas: al reanudarlo sigue desde
    /// ese día, sin apuntar de golpe todas las aportaciones que no se hicieron.
    public static func generar(
        planes: [PlanDeInversion], datos: DatosCartera, hoy: Date, calendario: Calendar = .madrid
    ) -> GeneracionDePlanes {
        var operaciones: [Operacion] = []
        var actualizados: [PlanDeInversion] = []

        for var plan in planes {
            defer { actualizados.append(plan) }
            guard plan.activo else {
                plan.generadoHasta = max(plan.generadoHasta ?? hoy, hoy)
                continue
            }
            for fecha in fechas(de: plan, despuesDe: plan.generadoHasta, hasta: hoy, calendario: calendario) {
                operaciones.append(aportacion(de: plan, el: fecha, datos: datos))
            }
            plan.generadoHasta = max(plan.generadoHasta ?? hoy, hoy)
        }
        return GeneracionDePlanes(operaciones: operaciones, planes: actualizados)
    }

    /// Una compra pendiente por el importe del plan, con la cantidad estimada a partir del
    /// último precio conocido (6 decimales, como las fracciones que venden los brókeres).
    public static func aportacion(de plan: PlanDeInversion, el fecha: Date, datos: DatosCartera) -> Operacion {
        let posicion = Cartera.posiciones(datos, al: fecha).first { $0.activo.id == plan.activoID }
        let precio = posicion?.precio ?? 0
        var cantidad = precio > 0 ? Cartera.redondear(plan.importe / precio, decimales: 6) : 0
        // Con un precio ínfimo la cuenta se sale de `Cotas`: la copia de seguridad rechazaría esa
        // cantidad. Se deja a cero, como cuando no hay precio, y se rellena al confirmar la compra.
        if !Cotas.admite(importe: cantidad) { cantidad = 0 }
        return Operacion(
            activoID: plan.activoID, fecha: fecha, tipo: .compra, cantidad: cantidad, precio: precio,
            estado: .pendiente, planID: plan.id)
    }

    /// El día `dia` de un mes, o el último si el mes es más corto.
    private static func diaDelPlan(_ dia: Int, en mes: Mes, calendario: Calendar) -> Date {
        let inicio = mes.inicio(calendario: calendario)
        let dias = calendario.range(of: .day, in: .month, for: inicio)?.count ?? 28
        return calendario.date(byAdding: .day, value: min(max(dia, 1), dias) - 1, to: inicio) ?? inicio
    }
}
