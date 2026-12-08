import EconoMyCore
import SwiftData
import SwiftUI

/// Adónde se va desde una sección de Estadísticas. Toda la pestaña navega igual (paso 7.8):
/// cada fila lleva un valor y los destinos se declaran una sola vez, en `destinosDeEstadisticas`.
/// Antes las secciones iban por valor y lo de dentro de cada sección, con la pantalla puesta
/// en la propia fila.
enum DestinoDeInforme: Hashable {
    /// Las transacciones de una categoría en el periodo.
    case transacciones(titulo: String, rango: RangoDeMeses, categoriaID: UUID?)
    /// Todos los productos comprados en el periodo.
    case productos
}

extension View {
    /// Declara los destinos de Estadísticas. Se pone una vez, en la raíz de su pila.
    func destinosDeEstadisticas(tipo: TipoPeriodo, desplazamiento: Int) -> some View {
        navigationDestination(for: SeccionInforme.self) { seccion in
            VistaSeccionInforme(seccion: seccion, tipo: tipo, desplazamiento: desplazamiento)
        }
        .navigationDestination(for: DestinoDeInforme.self) { destino in
            switch destino {
            case let .transacciones(titulo, rango, categoriaID):
                VistaMovimientosFiltrados(titulo: titulo, rango: rango, categoriaID: categoriaID)
            case .productos:
                ProductosDelPeriodo(tipo: tipo, desplazamiento: desplazamiento)
            }
        }
    }
}

/// Los productos del periodo que se está viendo, con su búsqueda.
private struct ProductosDelPeriodo: View {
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
        VistaProductos(productos: datos.productos, titulo: "Productos")
    }
}
