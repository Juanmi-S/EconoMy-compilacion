import EconoMyCore
import SwiftData
import SwiftUI

/// Pestaña Estadísticas (DESIGN.md): periodo y resumen arriba y, debajo, «Más detalle», una
/// fila por sección con el dato que la resume. Cada fila abre su pantalla.
struct VistaInformes: View {
    @Query private var movimientos: [MovimientoGuardado]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @Query private var tickets: [TicketGuardado]
    @Query private var cuentas: [CuentaGuardada]

    @State private var tipo: TipoPeriodo
    @State private var desplazamiento: Int
    @State private var memoria = Memoria<DatosPeriodo>()
    @Environment(\.dynamicTypeSize) private var tamanoLetra

    init(tipo: TipoPeriodo = .mes, desplazamiento: Int = 0) {
        _tipo = State(initialValue: tipo)
        _desplazamiento = State(initialValue: desplazamiento)
    }

    var body: some View {
        let datos = DatosPeriodo.de(
            tipo: tipo, desplazamiento: desplazamiento, cuentas: cuentas, movimientos: movimientos,
            categorias: categorias, tickets: tickets, memoria: memoria)

        NavigationStack {
            List {
                Section {
                    SelectorDePeriodo(tipo: $tipo, desplazamiento: $desplazamiento, rango: datos.rango)
                }

                Section("Resumen") {
                    ResumenDelPeriodo(datos: datos.informes)
                }

                Section("Más detalle") {
                    ForEach(SeccionInforme.allCases.filter { $0.disponible(en: tipo) }) { seccion in
                        NavigationLink(value: seccion) {
                            let textos = VStack(alignment: .leading, spacing: 2) {
                                Text(seccion.nombre)
                                Text(seccion.resumen(datos))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            // Con letra de accesibilidad el icono descuadra el texto: solo el texto.
                            if tamanoLetra.isAccessibilitySize {
                                textos
                            } else {
                                Label {
                                    textos
                                } icon: {
                                    Image(systemName: seccion.icono)
                                }
                            }
                        }
                    }
                }
            }
            .listSectionSpacing(.compact)
            .navigationTitle("Estadísticas")
            .tituloDePantalla(principal: true)
            .destinosDeEstadisticas(tipo: tipo, desplazamiento: desplazamiento)
        }
    }
}
