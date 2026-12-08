import Charts
import EconoMyCore
import SwiftData
import SwiftUI

/// Tarjeta de Inicio: cómo van los presupuestos del mes, con los dos más gastados.
struct SeccionPresupuestos: View {
    let estados: [EstadoPresupuesto]
    let categorias: [CategoriaGuardada]

    var body: some View {
        Section("Presupuestos") {
            if estados.isEmpty {
                NavigationLink {
                    VistaPresupuestos()
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ponle un límite a tus gastos")
                            Text("Recibirás un aviso al llegar al 80 % y al 100 %")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "chart.bar.doc.horizontal")
                    }
                }
            } else {
                let cerca = estados.filter { $0.nivel != .holgado }.count
                Text(cerca == 0 ? "Vas bien: ninguno pasa del 80 %."
                     : cerca == 1 ? "1 presupuesto pasa del 80 %." : "\(cerca) presupuestos pasan del 80 %.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(estados.prefix(2)) { estado in
                    let categoria = categorias.first { $0.id == estado.presupuesto.categoriaID }
                    VStack(alignment: .leading, spacing: 6) {
                        // Cuánto queda, no solo el porcentaje: es lo que se mira antes de gastar.
                        FilaAdaptable {
                            HStack(spacing: 12) {
                                IconoCategoria(icono: categoria?.icono ?? "tag.fill", color: categoria?.color ?? "#8E8E93", tamano: 30)
                                Text(categoria?.nombre ?? "Categoría borrada")
                            }
                        } cifra: {
                            HStack(spacing: 4) {
                                if estado.restante < 0 {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                }
                                Text(estado.textoRestante())
                                    .monospacedDigit()
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        }
                        BarraPresupuesto(fraccion: estado.fraccion)
                            .padding(.leading, 42)
                    }
                    .accessibilityElement(children: .combine)
                }
                NavigationLink(estados.count == 1 ? "Ver el presupuesto" : "Ver los \(estados.count) presupuestos") {
                    VistaPresupuestos()
                }
            }
        }
    }
}
