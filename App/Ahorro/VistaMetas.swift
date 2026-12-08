import EconoMyCore
import SwiftData
import SwiftUI

/// Fondo de emergencia y metas de ahorro (PRD, AHO-1 y AHO-2).
struct VistaMetas: View {
    @Query(sort: \MetaGuardada.nombre) private var metas: [MetaGuardada]
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query private var movimientos: [MovimientoGuardado]
    @Query private var categorias: [CategoriaGuardada]
    @Query private var activos: [ActivoGuardado]
    @Query private var operaciones: [OperacionGuardada]
    @Query private var precios: [PrecioGuardado]
    @AppStorage(FondoGuardado.claveCuenta) private var cuentaFondo = ""
    @AppStorage(FondoGuardado.claveMeses) private var mesesFondo = 6
    @State private var edicion: EdicionMeta?
    @State private var ajustandoFondo = false
    /// El cálculo, que no se repite mientras no cambien los datos (ver `CalculosMetas.de`).
    @State private var memoria = Memoria<CalculosMetas>()

    var body: some View {
        let calculos = CalculosMetas.de(
            cuentas: cuentas, movimientos: movimientos, categorias: categorias, activos: activos,
            operaciones: operaciones, precios: precios, metas: metas, cuentaFondo: cuentaFondo,
            mesesFondo: mesesFondo, memoria: memoria)
        let fondo = cuentas.first { $0.id.uuidString == cuentaFondo }.flatMap { cuenta in
            calculos.fondo.map { (cuenta, $0) }
        }

        List {
            Section {
                if let fondo {
                    TarjetaFondo(cuenta: fondo.0, fondo: fondo.1)
                }
                Button(fondo == nil ? "Elegir la cuenta del fondo" : "Cambiar cuenta u objetivo") { ajustandoFondo = true }
            } header: {
                Text("Fondo de emergencia")
            } footer: {
                if let fondo = fondo?.1, fondo.mesesDeMedia > 0 {
                    Text(fondo.mesesDeMedia == 1
                        ? "Gasto medio del último mes, sin la cuenta compartida."
                        : "Gasto medio de los últimos \(fondo.mesesDeMedia) meses, sin la cuenta compartida.")
                } else {
                    Text("El dinero para imprevistos: lo normal es que cubra de 3 a 6 meses de gasto.")
                }
            }

            ForEach(metas) { meta in
                let progreso = calculos.progresos[meta.id] ?? Ahorro.progreso(de: meta.nucleo, ahorrado: 0, hoy: .now)
                Section {
                    Button { edicion = .editar(meta) } label: {
                        TarjetaMeta(progreso: progreso)
                    }
                    .tint(.primary)
                    if let cuenta = cuentas.first(where: { $0.id == meta.cuentaID }) {
                        LabeledContent("Cuenta", value: cuenta.nombre)
                    }
                    if let limite = meta.fechaLimite {
                        LabeledContent("Fecha límite", value: Formato.fechaCorta(limite))
                    }
                }
            }

            if metas.isEmpty {
                Section {
                    Button("Crea tu primera meta") { edicion = .nueva }
                } footer: {
                    Text("Un viaje, la entrada de un piso… Cada meta va ligada a una cuenta (o a una hucha de tu banco): lo ahorrado es su saldo.")
                }
            }
        }
        .navigationTitle("Metas")
        .tituloDePantalla()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { edicion = .nueva } label: {
                    Label("Añadir meta", systemImage: "plus")
                }
            }
        }
        .sheet(item: $edicion) { edicion in
            FormularioMeta(meta: edicion.meta)
        }
        .sheet(isPresented: $ajustandoFondo) {
            FormularioFondo()
        }
    }
}

private struct TarjetaFondo: View {
    let cuenta: CuentaGuardada
    let fondo: FondoDeEmergencia

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(cuenta.nombre) cubre")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let meses = fondo.mesesCubiertos {
                Text(Plural.de(texto: Formato.editable(meses), "mes", "meses"))
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
                BarraPresupuesto(fraccion: meses / Decimal(fondo.objetivoMeses))
            } else {
                Text(Formato.dinero(fondo.saldo))
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
            }
            Text(detalle)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var detalle: String {
        guard let gasto = fondo.gastoMensual, let falta = fondo.falta else {
            return "Cuando tengas un mes completo de gastos, te diré cuántos meses cubre."
        }
        let base = "De gasto medio (\(Formato.dinero(gasto)) al mes)."
        return falta > 0
            ? "\(base) Para \(Plural.de(fondo.objetivoMeses, "mes", "meses")) te faltan \(Formato.dinero(falta))."
            : "\(base) Ya cubre \(fondo.objetivoMeses == 1 ? "tu mes" : "tus \(fondo.objetivoMeses) meses")."
    }
}

private struct TarjetaMeta: View {
    let progreso: ProgresoMeta

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        // Con letra de accesibilidad, lo ahorrado y el objetivo van uno debajo del otro.
        let cifras = tamanoLetra.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 4))
        VStack(alignment: .leading, spacing: 8) {
            // El icono pegado al nombre y los dos al borde de la tarjeta, como las cifras de
            // debajo: aquí no hay otras filas con las que alinear una columna de iconos.
            EtiquetaEnLinea(simbolo: progreso.meta.icono) { Text(progreso.meta.nombre) }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            cifras {
                Text(Formato.dinero(progreso.ahorrado))
                    .font(.title2.weight(.semibold))
                Text("de \(Formato.dinero(progreso.meta.objetivo))")
                    .foregroundStyle(.secondary)
            }
            BarraPresupuesto(fraccion: progreso.fraccion)
            Text(detalle)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var detalle: String {
        if progreso.conseguida { return "¡Conseguida!" }
        if let mensual = progreso.aportacionMensual, let limite = progreso.meta.fechaLimite {
            return "Aparta \(Formato.dinero(mensual)) al mes hasta \(Formato.mes(Mes(contiene: limite)).lowercased())."
        }
        if progreso.mesesRestantes == 0 { return "La fecha límite ya pasó: te faltan \(Formato.dinero(progreso.falta))." }
        return "Te faltan \(Formato.dinero(progreso.falta))."
    }
}
