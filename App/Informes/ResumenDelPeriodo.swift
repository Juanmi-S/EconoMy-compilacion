import EconoMyCore
import SwiftUI

/// Ingresos, gastos, ahorro y tasa de ahorro del periodo, con el cambio respecto al anterior.
struct ResumenDelPeriodo: View {
    let datos: DatosInformes

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        Group {
            if tamanoLetra.isAccessibilitySize {
                // Con letra de accesibilidad dos cifras no caben en una línea: una columna.
                VStack(alignment: .leading, spacing: 16) {
                    ingresos
                    gastos
                    ahorro
                    tasa
                }
            } else {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 16) {
                    GridRow {
                        ingresos
                        gastos
                    }
                    GridRow {
                        ahorro
                        tasa
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var ingresos: TarjetaDato {
        TarjetaDato(titulo: "Ingresos", valor: Formato.dinero(datos.resumen.ingresos), detalle: datos.cambio(\.ingresos))
    }

    private var gastos: TarjetaDato {
        TarjetaDato(titulo: "Gastos", valor: Formato.dinero(datos.resumen.gastos), detalle: datos.cambio(\.gastos))
    }

    private var ahorro: TarjetaDato {
        TarjetaDato(titulo: "Ahorro", valor: Formato.dinero(datos.resumen.ahorro))
    }

    private var tasa: TarjetaDato {
        TarjetaDato(
            titulo: "Tasa de ahorro", valor: datos.resumen.tasaDeAhorro.map(Formato.porcentaje) ?? "—",
            detalle: datos.enCurso ? "Periodo en curso" : nil)
    }
}
