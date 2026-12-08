import EconoMyCore
import SwiftUI

struct FilaMovimiento: View {
    let movimiento: MovimientoGuardado
    let categoria: CategoriaGuardada?
    let cuenta: CuentaGuardada?

    var body: some View {
        // Con letra de accesibilidad (DESIGN.md), el importe baja a su propia línea y los
        // nombres ocupan las líneas que necesiten: nada se corta (`FilaAdaptable`).
        FilaAdaptable {
            HStack(spacing: 12) {
                IconoCategoria(
                    icono: categoria?.icono ?? (movimiento.transferenciaPar != nil ? "arrow.left.arrow.right" : "questionmark"),
                    color: categoria?.color ?? "#8E8E93")
                VStack(alignment: .leading, spacing: 2) {
                    Text(movimiento.titulo)
                        .unaLineaSalvoConLetraGrande()
                    HStack(spacing: 4) {
                        if movimiento.estado == .porRevisar, let icono = iconoOrigen {
                            Image(systemName: icono)
                                .accessibilityLabel(movimiento.origenCategoria == .ia ? "Categoría sugerida por Apple Intelligence" : "Categoría puesta por una regla")
                        }
                        Text(subtitulo)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .unaLineaSalvoConLetraGrande()
                }
            }
        } cifra: {
            Text(Formato.dinero(movimiento.importe))
                .monospacedDigit()
                .foregroundStyle(movimiento.importe > 0 ? Estilo.ingreso : Color.primary)
        }
        // Como los correos sin leer en Mail: un punto del color de marca en el margen.
        .overlay(alignment: .leading) {
            if movimiento.estado == .porRevisar {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 8, height: 8)
                    .offset(x: -14)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(movimiento.estado == .porRevisar ? "Por revisar" : "")
    }

    private var iconoOrigen: String? {
        switch movimiento.origenCategoria {
        case .ia: "sparkles"
        case .regla: "checklist"
        case .usuario, nil: nil
        }
    }

    private var subtitulo: String {
        var partes = [categoria?.nombre ?? (movimiento.transferenciaPar != nil ? "Transferencia" : "Sin categoría")]
        if let cuenta { partes.append(cuenta.nombre) }
        return partes.joined(separator: " · ")
    }
}
