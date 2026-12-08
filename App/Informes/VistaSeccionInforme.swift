import EconoMyCore
import SwiftData
import SwiftUI

/// Una sección de Estadísticas en su propia pantalla, para el periodo elegido.
struct VistaSeccionInforme: View {
    let seccion: SeccionInforme
    let tipo: TipoPeriodo
    let desplazamiento: Int

    @Query private var movimientos: [MovimientoGuardado]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @Query private var tickets: [TicketGuardado]
    @Query private var cuentas: [CuentaGuardada]
    @State private var memoria = Memoria<DatosPeriodo>()

    var body: some View {
        let datos = DatosPeriodo.de(
            tipo: tipo, desplazamiento: desplazamiento, cuentas: cuentas, movimientos: movimientos,
            categorias: categorias, tickets: tickets, memoria: memoria)

        List {
            contenido(datos)
        }
        .listSectionSpacing(.compact)
        .navigationTitle(seccion.titulo)
        .tituloDePantalla()
    }

    @ViewBuilder
    private func contenido(_ datos: DatosPeriodo) -> some View {
        let informes = datos.informes
        let periodo = Formato.rango(datos.rango)

        switch seccion {
        case .categorias:
            let categoriasPorID = Dictionary(categorias.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
            Section(periodo) {
                if informes.porCategoria.isEmpty {
                    Text("Sin gastos en este periodo")
                        .foregroundStyle(.secondary)
                }
                ForEach(informes.porCategoria) { gasto in
                    let categoria = gasto.categoriaID.flatMap { categoriasPorID[$0] }
                    NavigationLink(value: DestinoDeInforme.transacciones(
                        titulo: categoria?.nombre ?? "Sin categoría",
                        rango: datos.rango, categoriaID: gasto.categoriaID)
                    ) {
                        FilaGastoCategoria(
                            categoria: categoria, gasto: gasto,
                            totalGastos: informes.resumen.gastos,
                            maximo: informes.porCategoria.first?.total ?? 1)
                    }
                }
            }

        case .compra:
            Section {
                if datos.tickets.isEmpty {
                    Text("Importa tus tickets (Transacciones → Importar) para ver en qué se va la compra y qué productos compras más.")
                        .foregroundStyle(.secondary)
                }
                ForEach(datos.porTipo) { fila in
                    FilaTipoProducto(fila: fila, total: datos.totalCompras, maximo: datos.porTipo.first?.gasto ?? 1)
                }
            } header: {
                Text(periodo)
            } footer: {
                if !datos.tickets.isEmpty {
                    Text(datos.tickets.count == 1 ? "Según 1 ticket de este periodo." : "Según \(datos.tickets.count) tickets de este periodo.")
                }
            }
            if !datos.productos.isEmpty {
                Section("Lo que más compras") {
                    ForEach(datos.productos.prefix(5)) { producto in
                        FilaResumenProducto(producto: producto)
                    }
                    if datos.productos.count > 5 {
                        NavigationLink("Ver los \(datos.productos.count) productos", value: DestinoDeInforme.productos)
                    }
                }
            }

        case .ingresosYGastos:
            Section {
                GraficoIngresosGastos(resumenes: informes.evolucion)
            } header: {
                Text(periodo)
            } footer: {
                Text("Toca una barra para ver las cifras del mes. El mes en curso aparece atenuado porque aún no ha terminado.")
            }

        case .ahorro:
            Section {
                GraficoAhorroMensual(resumenes: informes.evolucion)
            } header: {
                Text(periodo)
            } footer: {
                Text("Hacia arriba, lo que te sobró; hacia abajo y en rojo, los meses en que gastaste más de lo que ingresaste.")
            }

        case .ritmo:
            if let ritmo = informes.ritmo {
                Section(periodo) {
                    VStack(alignment: .leading, spacing: 12) {
                        GraficoRitmo(
                            actual: ritmo.actual, anterior: ritmo.anterior,
                            nombreActual: Formato.nombreMes(datos.rango.inicio).conMayuscula,
                            nombreAnterior: Formato.nombreMes(datos.rango.inicio.anterior).conMayuscula,
                            diasDelMes: ritmo.diasDelMes)
                        Text(ritmo.resumen)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

        case .reparto:
            let reparto = informes.reparto
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    if reparto.ingresos <= 0 {
                        Text("Sin ingresos en este periodo: el reparto se calcula sobre lo que ingresas.")
                            .foregroundStyle(.secondary)
                    } else {
                        FilaReparto(nombre: "Necesidades", importe: reparto.necesidades,
                                    fraccion: reparto.fraccion(reparto.necesidades), objetivo: 0.5, esMaximo: true)
                        FilaReparto(nombre: "Caprichos", importe: reparto.caprichos,
                                    fraccion: reparto.fraccion(reparto.caprichos), objetivo: 0.3, esMaximo: true)
                        FilaReparto(nombre: "Ahorro", importe: reparto.ahorro,
                                    fraccion: reparto.fraccion(reparto.ahorro), objetivo: 0.2, esMaximo: false)
                        if reparto.sinCategoria > 0 {
                            Text("\(Formato.dinero(reparto.sinCategoria)) en gastos sin categoría no entran en el reparto.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text(periodo)
            } footer: {
                Text("La regla 50/30/20 propone dedicar como mucho el 50 % de los ingresos a necesidades y el 30 % a caprichos, y ahorrar al menos el 20 %. El grupo de cada categoría se cambia en Ajustes → Categorías.")
            }

        case .comercios:
            Section(periodo) {
                if informes.comercios.isEmpty {
                    Text("Sin gastos en este periodo")
                        .foregroundStyle(.secondary)
                }
                ForEach(informes.comercios) { comercio in
                    FilaComercio(comercio: comercio, maximo: informes.comercios.first?.total ?? 1)
                }
            }
        }
    }
}
