import Charts
import EconoMyCore
import SwiftData
import SwiftUI

/// Ficha de un activo: valor, precio, ganancia, plan de inversión y operaciones.
struct VistaActivo: View {
    let activo: ActivoGuardado

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    @Query(sort: \OperacionGuardada.fecha, order: .reverse) private var operaciones: [OperacionGuardada]
    @Query(sort: \PrecioGuardado.fecha, order: .reverse) private var precios: [PrecioGuardado]
    @Query private var planes: [PlanGuardado]
    @AppStorage(ServicioPrecios.claveActivados) private var preciosAutomaticos = false
    @State private var hoja: Hoja?
    @State private var borradoPedido: BorradoDeOperacionPedido?
    /// El activo, cuando se ha pedido borrarlo desde su formulario: se borra al salir de esta ficha.
    @State private var porBorrar: Borrable?

    private enum Hoja: Identifiable {
        case precio, nuevaOperacion, plan, editarActivo
        case operacion(OperacionGuardada)

        var id: String {
            switch self {
            case .precio: "precio"
            case .nuevaOperacion: "nueva"
            case .plan: "plan"
            case .editarActivo: "activo"
            case .operacion(let operacion): operacion.id.uuidString
            }
        }
    }

    var body: some View {
        let propias = operaciones.filter { $0.activoID == activo.id }
        let datos = DatosCartera(
            activos: [activo.nucleo],
            operaciones: propias.map(\.nucleo),
            precios: precios.filter { $0.activoID == activo.id }.map(\.nucleo))
        let posicion = Cartera.posiciones(datos, al: .now).first
        let plan = planes.first { $0.activoID == activo.id }
        let variacion = Cotizaciones.variacion(datos.precios)
        let serie = Cotizaciones.serie(
            datos.precios, desde: Calendar.madrid.date(byAdding: .month, value: -3, to: .now) ?? .now)

        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text([activo.tipo.nombre, activo.isin].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(Formato.dinero(posicion?.valor ?? 0))
                        .font(.title.weight(.semibold))
                        .monospacedDigit()
                    if let posicion, let precio = posicion.precio, let fecha = posicion.fechaPrecio {
                        Text("\(Plural.de(texto: Formato.cantidad(posicion.cantidad), "participación", "participaciones")) a \(Formato.precio(precio)), precio del \(Formato.diaYMes(fecha))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let variacion {
                        LineaVariacion(variacion: variacion)
                    }
                }
                .padding(.vertical, 4)
                Button("Actualizar precio") { hoja = .precio }
            } footer: {
                if let nota = notaDelPrecio {
                    Text(nota)
                }
            }

            if serie.count >= 2, let primero = serie.first, let ultimo = serie.last {
                Section {
                    GraficoPrecio(serie: serie)
                        .frame(height: 160)
                        .padding(.vertical, 6)
                } header: {
                    Text("Evolución del precio")
                } footer: {
                    let cambio = primero.valor > 0 ? (ultimo.valor - primero.valor) / primero.valor : 0
                    Text("Del \(Formato.diaYMes(primero.fecha)) al \(Formato.diaYMes(ultimo.fecha)): \(cambio >= 0 ? "+" : "")\(Formato.porcentaje(tasa: Double(truncating: cambio as NSDecimalNumber))).")
                }
            }

            if let posicion, posicion.cantidad > 0 {
                Section {
                    LabeledContent("Precio medio", value: posicion.precioMedio.map(Formato.precio) ?? "—")
                    LabeledContent("Coste", value: Formato.dinero(posicion.coste))
                    LabeledContent("Ganancia") {
                        Text(Formato.conSigno(posicion.ganancia)
                             + (posicion.coste > 0 ? " · \(Formato.porcentajeConSigno(posicion.ganancia / posicion.coste))" : ""))
                            .foregroundStyle(posicion.ganancia > 0 ? Estilo.ingreso : Color.primary)
                            .monospacedDigit()
                    }
                }
            }

            Section {
                if let plan {
                    Button { hoja = .plan } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(plan.nucleo.descripcion)
                            Text(plan.activo ? "Cada compra queda por confirmar hasta que la revises." : "En pausa")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.primary)
                } else {
                    Button("Crear un plan de inversión") { hoja = .plan }
                }
            } header: {
                Text("Plan de inversión")
            }

            Section {
                // Las últimas; las demás, en su pantalla (DESIGN.md: cinco y «Ver todas»).
                ForEach(propias.prefix(VistaOperaciones.aLaVista)) { operacion in
                    FilaOperacionEditable(
                        operacion: operacion,
                        alTocar: { hoja = .operacion(operacion) },
                        alPedirBorrado: { borradoPedido = $0 })
                }
                if let enlace = VistaOperaciones.enlace(propias.count) {
                    NavigationLink(enlace) { VistaOperaciones(activo: activo) }
                }
                Button("Añadir operación") { hoja = .nuevaOperacion }
            } header: {
                Text("Operaciones")
            } footer: {
                Text("Compras, ventas, dividendos y comisiones. Las de antes de la fecha de saldo de la cuenta no mueven su efectivo.")
            }
        }
        .navigationTitle(activo.nombre)
        .tituloDePantalla()
        .borradoDeOperacion($borradoPedido)
        .refreshable {
            if preciosAutomaticos {
                await ServicioPrecios.actualizar(contexto: contexto, forzar: true, soloActivo: activo.id)
            }
        }
        .toolbar {
            Button("Editar") { hoja = .editarActivo }
        }
        .sheet(item: $hoja, onDismiss: {
            // Cerrada la hoja, se sale de la ficha; el activo se borra cuando ya no está en pantalla.
            if porBorrar != nil { cerrar() }
        }) { hoja in
            switch hoja {
            case .precio:
                FormularioPrecio(activo: activo, ultimo: posicion?.precio)
            case .nuevaOperacion:
                FormularioOperacion(activoID: activo.id, operacion: nil)
            case .operacion(let operacion):
                FormularioOperacion(activoID: activo.id, operacion: operacion)
            case .plan:
                FormularioPlan(activoID: activo.id, plan: plan)
            case .editarActivo:
                FormularioActivo(cuentaID: activo.cuentaID, activo: activo, alBorrar: { porBorrar = $0 })
            }
        }
        .borraAlSalir(porBorrar)
    }

    /// De dónde sale el precio cuando los precios automáticos están activados.
    private var notaDelPrecio: String? {
        guard preciosAutomaticos else { return nil }
        if ServicioPrecios.noEncontrados.contains(activo.id) {
            return activo.isin.limpio.isEmpty && activo.tipo != .cripto
                ? "Añade su ISIN (Editar) para que el precio se ponga solo."
                : "No aparece en Yahoo Finance con su ISIN: ponle el precio a mano."
        }
        guard !activo.ticker.isEmpty else { return nil }
        return "Precio de Yahoo Finance (\(activo.ticker)). Desliza hacia abajo para ponerlo al día."
    }
}

/// «Sube 0,8 % desde el 1 dic (+1,05 €)»: el último precio frente al de un día anterior.
private struct LineaVariacion: View {
    let variacion: Cotizaciones.Variacion

    var body: some View {
        let fraccion = Double(truncating: variacion.fraccion as NSDecimalNumber)
        let desde = Formato.diaYMes(variacion.anterior.fecha)
        let texto = variacion.diferencia == 0
            ? "Igual que el \(desde)"
            : "\(variacion.diferencia > 0 ? "Sube" : "Baja") \(Formato.porcentaje(tasa: abs(fraccion))) desde el \(desde) (\(Formato.conSigno(variacion.diferencia)))"
        EtiquetaEnLinea(simbolo: variacion.diferencia > 0 ? "arrow.up.right" : variacion.diferencia < 0 ? "arrow.down.right" : "equal") {
            Text(texto)
        }
        .font(.subheadline)
        .foregroundStyle(variacion.diferencia > 0 ? Estilo.ingreso : Color.secondary)
        .monospacedDigit()
    }
}

/// El precio de cada día de los últimos tres meses.
private struct GraficoPrecio: View {
    let serie: [PrecioActivo]
    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde

    var body: some View {
        Chart(serie, id: \.fecha) { precio in
            LineMark(
                x: .value("Día", precio.fecha, unit: .day),
                y: .value("Precio", Formato.doble(precio.valor)))
                .interpolationMethod(.monotone)
                .foregroundStyle(acento.color)
                .accessibilityLabel(Formato.fechaCorta(precio.fecha))
                .accessibilityValue(Formato.precio(precio.valor))
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            // En hora de Madrid, como el resto de gráficas; «aligned» deja la última etiqueta dentro.
            AxisMarks(preset: .aligned, values: .stride(by: .month)) { _ in
                AxisGridLine()
                AxisValueLabel(format: Formato.estiloMesCorto)
            }
        }
        .accessibilityLabel("Evolución del precio")
    }
}

struct FilaOperacion: View {
    let operacion: OperacionGuardada

    var body: some View {
        FilaAdaptable(espacio: 10) {
            HStack(spacing: 10) {
                if operacion.estado == .pendiente {
                    Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(operacion.estado == .pendiente ? "Compra por confirmar" : operacion.tipo.nombre)
                    Text(detalle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } cifra: {
            Text(Formato.dinero(operacion.nucleo.flujo))
                .monospacedDigit()
                .foregroundStyle(operacion.nucleo.flujo > 0 ? Estilo.ingreso : Color.primary)
        }
        .accessibilityElement(children: .combine)
    }

    private var detalle: String {
        var partes = [Formato.fechaCorta(operacion.fecha)]
        if operacion.tipo != .comision {
            partes.append("\(Formato.cantidad(operacion.cantidad)) × \(Formato.precio(operacion.precio))")
        }
        if operacion.gastos > 0 {
            partes.append("\(operacion.tipo == .dividendo ? "retención" : "comisión") \(Formato.dinero(operacion.gastos))")
        }
        return partes.joined(separator: " · ")
    }
}

extension TipoOperacion {
    var nombre: String {
        switch self {
        case .compra: "Compra"
        case .venta: "Venta"
        case .dividendo: "Dividendo"
        case .comision: "Comisión"
        }
    }
}
