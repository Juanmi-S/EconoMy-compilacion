import EconoMyCore
import SwiftData
import SwiftUI

/// La cartera: valor, aportado, ganancia, TIR, compras por confirmar, posiciones, reparto
/// frente al objetivo y planes (PRD, INV-1 a INV-4).
struct VistaCartera: View {
    /// La cuenta de inversión que se mira; `nil` para toda la cartera.
    var cuentaID: UUID?

    @Query private var activos: [ActivoGuardado]
    @Query(sort: \OperacionGuardada.fecha, order: .reverse) private var operaciones: [OperacionGuardada]
    @Query private var precios: [PrecioGuardado]
    @Query private var planes: [PlanGuardado]
    @Query private var cuentas: [CuentaGuardada]
    @AppStorage(RepartoObjetivo.clave) private var objetivoGuardado = ""
    @AppStorage(ServicioPrecios.claveActivados) private var preciosAutomaticos = false
    @Environment(\.modelContext) private var contexto
    @State private var anadiendo = false
    @State private var confirmando: OperacionGuardada?
    @State private var cambiandoObjetivo = false

    // Esta pantalla no crea ninguna consulta en su `init`. Se llega a ella por un enlace desde
    // Inicio y desde ella se abre la ficha de un activo; cuando creaba aquí la consulta de sus
    // transacciones, la app se quedaba colgada al abrir la ficha (comprobado en el simulador:
    // tres tandas colgada con la consulta aquí, ninguna desde que la pide `CabeceraConEfectivo`).
    init(cuentaID: UUID? = nil) {
        self.cuentaID = cuentaID
    }

    var body: some View {
        let propios = activos.filter { cuentaID == nil || $0.cuentaID == cuentaID }
        let ids = Set(propios.map(\.id))
        let datos = DatosCartera(
            activos: propios.map(\.nucleo),
            operaciones: operaciones.filter { ids.contains($0.activoID) }.map(\.nucleo),
            precios: precios.filter { ids.contains($0.activoID) }.map(\.nucleo))
        let objetivo = RepartoObjetivo.leer(objetivoGuardado)
        let resumen = Cartera.resumen(datos, objetivo: objetivo, al: .now)
        let pendientes = operaciones.filter { $0.estado == .pendiente && ids.contains($0.activoID) }
            .sorted { $0.fecha < $1.fecha }

        List {
            if propios.isEmpty {
                ContentUnavailableView {
                    Label("Añade tus inversiones", systemImage: "chart.line.uptrend.xyaxis")
                } description: {
                    Text("Da de alta cada activo con su ISIN o su nombre y la posición que ya tienes. Los planes de inversión apuntarán las compras solos.")
                } actions: {
                    Button("Añadir activo") { anadiendo = true }
                        .buttonStyle(.principal)
                }
                .listRowBackground(Color.clear)
            } else {
                Section {
                    CabeceraConEfectivo(resumen: resumen, cuenta: cuentas.first { $0.id == cuentaID }, datos: datos)
                }

                if !pendientes.isEmpty {
                    Section {
                        ForEach(pendientes) { operacion in
                            Button { confirmando = operacion } label: {
                                FilaAportacionPendiente(
                                    operacion: operacion,
                                    activo: activos.first { $0.id == operacion.activoID },
                                    plan: planes.first { $0.id == operacion.planID })
                            }
                            .tint(.primary)
                        }
                    } header: {
                        Text("Por confirmar")
                    } footer: {
                        Text("Cada plan apunta su compra en la fecha prevista. Confírmala con la cantidad y el precio reales.")
                    }
                }

                Section {
                    ForEach(resumen.posiciones) { posicion in
                        NavigationLink {
                            if let activo = activos.first(where: { $0.id == posicion.activo.id }) {
                                VistaActivo(activo: activo)
                            }
                        } label: {
                            FilaPosicion(posicion: posicion)
                        }
                    }
                    // Los activos sin participaciones (vendidos o recién dados de alta) también se pueden abrir.
                    ForEach(propios.filter { activo in !resumen.posiciones.contains { $0.activo.id == activo.id } }) { activo in
                        NavigationLink {
                            VistaActivo(activo: activo)
                        } label: {
                            LabeledContent(activo.nombre, value: "Sin participaciones")
                        }
                    }
                } header: {
                    Text("Posiciones")
                } footer: {
                    Text(notaDePrecios(desde: resumen.precioMasAntiguo, activos: propios))
                }

                if !resumen.reparto.isEmpty {
                    Section {
                        ForEach(resumen.reparto) { reparto in
                            FilaRepartoPorTipo(reparto: reparto)
                        }
                        Button("Cambiar el reparto objetivo") { cambiandoObjetivo = true }
                    } header: {
                        Text("Reparto")
                    } footer: {
                        Text(objetivo.isEmpty ? "Fija un reparto objetivo para ver cuánto te desvías." : "La raya marca tu objetivo.")
                    }
                }

                let planesPropios = planes.filter { ids.contains($0.activoID) }
                if !planesPropios.isEmpty {
                    Section {
                        ForEach(planesPropios) { plan in
                            if let activo = activos.first(where: { $0.id == plan.activoID }) {
                                NavigationLink {
                                    VistaActivo(activo: activo)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(activo.nombre)
                                        Text(plan.nucleo.descripcion)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("Planes de inversión")
                    }
                }
            }
        }
        // «Inversiones», no «Cartera»: Cartera es la app de Apple donde están las tarjetas.
        .navigationTitle("Inversiones")
        .tituloDePantalla()
        .refreshable {
            if preciosAutomaticos {
                await ServicioPrecios.actualizar(contexto: contexto, forzar: true)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { anadiendo = true } label: {
                    Label("Añadir activo", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $anadiendo) {
            FormularioActivo(cuentaID: cuentaID)
        }
        .sheet(item: $confirmando) { operacion in
            FormularioOperacion(activoID: operacion.activoID, operacion: operacion)
        }
        .sheet(isPresented: $cambiandoObjetivo) {
            FormularioRepartoObjetivo()
        }
    }

    /// De cuándo son los precios, de dónde salen y cómo ponerlos al día.
    private func notaDePrecios(desde fecha: Date?, activos: [ActivoGuardado]) -> String {
        var partes: [String] = []
        let delDia = fecha.map { "Precios del \(Formato.diaYMes($0))" } ?? "Sin precios todavía"
        if preciosAutomaticos {
            partes.append("\(delDia), de Yahoo Finance. Desliza hacia abajo para ponerlos al día.")
            let sinPrecio = activos.filter { ServicioPrecios.noEncontrados.contains($0.id) }.map(\.nombre)
            if !sinPrecio.isEmpty {
                partes.append("Sin precio automático: \(sinPrecio.formatted(.list(type: .and).locale(Formato.es))). Toca el activo para ponérselo a mano.")
            }
        } else {
            partes.append("\(delDia). Toca un activo para actualizar su precio, o activa los precios automáticos en Ajustes.")
        }
        return partes.joined(separator: " ")
    }
}

/// La cabecera con el efectivo de la cuenta de inversión (su saldo más lo que han movido sus
/// operaciones). Pide solo las transacciones de esa cuenta, que es lo único que usa el efectivo;
/// para toda la cartera no hace falta ninguna (se pide una cuenta que no existe). La consulta va
/// aquí, en una vista sin enlaces a otras pantallas, y no en `VistaCartera` (ver su `init`).
private struct CabeceraConEfectivo: View {
    let resumen: ResumenCartera
    let cuenta: CuentaGuardada?
    let datos: DatosCartera

    @Query private var movimientos: [MovimientoGuardado]
    @State private var memoria = Memoria<Decimal?>()

    init(resumen: ResumenCartera, cuenta: CuentaGuardada?, datos: DatosCartera) {
        self.resumen = resumen
        self.cuenta = cuenta
        self.datos = datos
        _movimientos = Query(filter: Consultas.deLaCuenta(cuenta?.id ?? Consultas.cuentaQueNoExiste))
    }

    var body: some View {
        CabeceraCartera(
            resumen: resumen,
            efectivo: EfectivoDeInversion.de(cuenta: cuenta, movimientos: movimientos, datos: datos, memoria: memoria))
    }
}

private struct CabeceraCartera: View {
    let resumen: ResumenCartera
    let efectivo: Decimal?

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Valor de tus inversiones")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Formato.dinero(resumen.valor))
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
                if let efectivo, efectivo != 0 {
                    Text("Y \(Formato.dinero(efectivo)) en efectivo en la cuenta")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // Con letra de accesibilidad los tres datos van uno debajo de otro.
            let grande = tamanoLetra.isAccessibilitySize
            let disposicion = grande
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
            disposicion {
                Dato(titulo: "Aportado", valor: Formato.dinero(resumen.aportado))
                if !grande { Spacer() }
                Dato(titulo: "Ganancia", valor: Formato.conSigno(resumen.ganancia),
                     color: resumen.ganancia > 0 ? Estilo.ingreso : .primary)
                if !grande { Spacer() }
                Dato(titulo: "TIR anual", valor: resumen.tir.map { Formato.porcentaje(tasa: $0) } ?? "—")
            }
        }
        .padding(.vertical, 4)
    }

    private struct Dato: View {
        let titulo: String
        let valor: String
        var color: Color = .primary

        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(valor)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                    .monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct FilaRepartoPorTipo: View {
    let reparto: RepartoPorTipo

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FilaAdaptable {
                Text(reparto.tipo.nombre)
            } cifra: {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Formato.porcentaje(reparto.fraccion))
                        .monospacedDigit()
                    if let objetivo = reparto.objetivo {
                        Text("Objetivo: \(Formato.porcentaje(objetivo))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            BarraConObjetivo(fraccion: reparto.fraccion, objetivo: reparto.objetivo)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct FilaAportacionPendiente: View {
    let operacion: OperacionGuardada
    let activo: ActivoGuardado?
    let plan: PlanGuardado?

    var body: some View {
        FilaAdaptable {
            HStack(spacing: 12) {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 2) {
                    Text(activo?.nombre ?? "Activo borrado")
                    Text("Plan · \(Formato.proximoDia(operacion.fecha))\(operacion.cantidad > 0 ? " · unas \(Formato.cantidad(operacion.cantidad)) part." : "")")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } cifra: {
            Text(Formato.dinero(-(plan?.importe ?? operacion.nucleo.bruto)))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Confirma la compra con la cantidad y el precio reales")
    }
}

extension TipoActivo {
    var nombre: String {
        switch self {
        case .etf: "ETF"
        case .accion: "Acción"
        case .fondo: "Fondo"
        case .cripto: "Cripto"
        case .bono: "Bono"
        }
    }

    var icono: String {
        switch self {
        case .etf: "chart.line.uptrend.xyaxis"
        case .accion: "building.2"
        case .fondo: "chart.pie"
        case .cripto: "bitcoinsign.circle"
        case .bono: "doc.text"
        }
    }
}

extension PlanDeInversion {
    /// «150,00 € el día 1 de cada mes».
    var descripcion: String {
        let importe = Formato.dinero(self.importe)
        return switch periodicidad {
        case .semanal: "\(importe) cada semana"
        case .quincenal: "\(importe) cada dos semanas"
        case .mensual: "\(importe) el día \(dia) de cada mes"
        case .trimestral: "\(importe) el día \(dia) cada tres meses"
        }
    }
}
