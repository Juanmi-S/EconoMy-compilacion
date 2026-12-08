import EconoMyCore
import SwiftData
import SwiftUI

struct FilaPresupuesto: View {
    let estado: EstadoPresupuesto
    let categoria: CategoriaGuardada?
    let mesTerminado: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FilaAdaptable {
                HStack(spacing: 12) {
                    IconoCategoria(icono: categoria?.icono ?? "tag.fill", color: categoria?.color ?? "#8E8E93", tamano: 30)
                    Text(categoria?.nombre ?? "Categoría borrada")
                }
            } cifra: {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Formato.dinero(estado.gastado))
                        .monospacedDigit()
                    Text("de \(Formato.dinero(estado.limite))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            BarraPresupuesto(fraccion: estado.fraccion)
                .padding(.leading, 42)
            HStack(spacing: 4) {
                if estado.restante < 0 {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                Text(detalle)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.leading, 42)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var detalle: String {
        let texto = estado.textoRestante(mesTerminado: mesTerminado)
        guard !mesTerminado, let porDia = estado.porDia else { return texto }
        return "\(texto) · \(Formato.dinero(porDia)) al día"
    }
}
