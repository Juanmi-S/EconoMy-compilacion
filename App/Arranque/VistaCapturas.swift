import EconoMyCore
import SwiftData
import SwiftUI

// Solo en depuración: la compilación que se instala en el iPhone no lleva este código.
#if DEBUG

/// Muestra una pantalla concreta para fotografiarla desde la compilación en la nube.
/// Solo se llega aquí con el argumento "-capturas <pantalla>" en depuración.
struct VistaCapturas: View {
    let pantalla: String

    var body: some View {
        switch pantalla {
        case "configuracion":
            VistaConfiguracionInicial()
        case "configuracion-cuentas":
            VistaConfiguracionInicial(paso: .cuentas)
        case "entidad":
            CapturaSelectorEntidad(tipo: .corriente)
        case "entidad-broker":
            CapturaSelectorEntidad(tipo: .inversion)
        case "entidad-buscar":
            CapturaSelectorEntidad(tipo: .corriente, busqueda: "caja laboral")
        case "movimientos":
            VistaPrincipal(pestana: .movimientos)
        case "movimientos-filtrado":
            CapturaMovimientosFiltrados(mes: Mes(contiene: .now))
        // El mes pasado, completo en los datos de ejemplo: los totales son solo los de Supermercado.
        case "movimientos-filtrado-pasado":
            CapturaMovimientosFiltrados(mes: Mes(contiene: .now).anterior)
        case "formulario":
            FormularioMovimiento(movimiento: nil)
        case "ajustes":
            NavigationStack { VistaAjustes() }
        case "avisos":
            NavigationStack { VistaAvisos() }
        case "cuentas":
            NavigationStack { VistaCuentas() }
        case "categorias":
            NavigationStack { VistaCategorias() }
        case "copia":
            NavigationStack { VistaCopiaDeSeguridad() }
        case "acento":
            NavigationStack { VistaColorAcento() }
        // Las mismas pantallas abiertas desde Inicio, con la flecha de volver en la barra.
        case "ajustes-atras":
            CapturaConAtras { VistaAjustes() }
        case "presupuestos-atras":
            CapturaConAtras { VistaPresupuestos(mes: Mes(contiene: .now).anterior) }
        case "porrevisar":
            NavigationStack { VistaPorRevisar() }
        case "guia-atajo":
            NavigationStack { VistaGuiaAtajo() }
        case "reglas":
            NavigationStack { VistaReglas() }
        case "importar-extracto":
            CapturaImportarExtracto(revisando: false)
        case "revisar-importacion":
            CapturaImportarExtracto(revisando: true)
        // El mes pasado, completo en los datos de ejemplo (el actual puede estar casi vacío).
        case "presupuestos":
            NavigationStack { VistaPresupuestos(mes: Mes(contiene: .now).anterior) }
        case "presupuesto":
            CapturaPresupuesto()
        case "recurrentes":
            NavigationStack { VistaPagosRecurrentes() }
        case "cartera":
            CapturaCartera(activo: false)
        case "activo":
            CapturaCartera(activo: true)
        // Precios reales de Yahoo Finance en lugar de los inventados: prueban la red de verdad.
        case "activo-en-vivo":
            CapturaPreciosEnVivo(activo: true)
        case "cartera-en-vivo":
            CapturaPreciosEnVivo(activo: false)
        case "metas":
            NavigationStack { VistaMetas() }
        case "emy":
            VistaEmy()
        case "emy-respuesta":
            VistaEmy(preguntasIniciales: ["¿Cuánto gasté en restaurantes el mes pasado?"])
        case "emy-resumen":
            VistaEmy(preguntasIniciales: ["Resume el mes pasado"])
        case "emy-comparar":
            let pasado = Mes(contiene: .now).anterior
            VistaEmy(preguntasIniciales: ["Compara \(Formato.nombreMes(pasado)) con \(Formato.nombreMes(pasado.anterior))"])
        case "emy-comercios":
            VistaEmy(preguntasIniciales: ["¿Gasto más en Mercadona o en Carrefour?"])
        case "emy-consejos":
            VistaEmy(preguntasIniciales: ["¿En qué puedo ahorrar?"])
        case "asignar-columnas":
            CapturaAsignarColumnas()
        case "importar-ticket":
            VistaImportarTicket(fuente: nil, leido: DatosDemo.ticketLeido)
        case "ticket":
            CapturaTicket()
        case "informes-compras":
            NavigationStack {
                VistaSeccionInforme(seccion: .compra, tipo: .mes, desplazamiento: -1)
                    .destinosDeEstadisticas(tipo: .mes, desplazamiento: -1)
            }
        case "cuenta-compartida":
            CapturaCuentaCompartida()
        case "cuenta-formulario":
            CapturaFormularioCuenta()
        case "cuenta-detalle":
            CapturaDetalleCuenta()
        // Informes del mes pasado, que tiene el mes completo en los datos de ejemplo.
        case "informes":
            VistaInformes(tipo: .mes, desplazamiento: -1)
        case "informes-categorias":
            NavigationStack {
                VistaSeccionInforme(seccion: .categorias, tipo: .mes, desplazamiento: -1)
                    .destinosDeEstadisticas(tipo: .mes, desplazamiento: -1)
            }
        case "informes-evolucion":
            NavigationStack {
                VistaSeccionInforme(seccion: .ingresosYGastos, tipo: .doceMeses, desplazamiento: 0)
                    .destinosDeEstadisticas(tipo: .doceMeses, desplazamiento: 0)
            }
        case "informes-ritmo":
            NavigationStack {
                VistaSeccionInforme(seccion: .ritmo, tipo: .mes, desplazamiento: -1)
                    .destinosDeEstadisticas(tipo: .mes, desplazamiento: -1)
            }
        case "informes-reparto":
            NavigationStack {
                VistaSeccionInforme(seccion: .reparto, tipo: .mes, desplazamiento: -1)
                    .destinosDeEstadisticas(tipo: .mes, desplazamiento: -1)
            }
        case "bloqueo":
            VistaBloqueo(desbloquear: {})
        default:
            VistaPrincipal(pestana: .inicio)
        }
    }
}

/// El extracto inventado de la cuenta Nómina del mes pasado, ya elegido.
private struct CapturaImportarExtracto: View {
    let revisando: Bool
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query private var movimientos: [MovimientoGuardado]

    var body: some View {
        if let nomina = cuentas.first, !movimientos.isEmpty {
            let mes = Formato.nombreMes(Mes(contiene: .now).anterior)
            VistaImportarExtracto(
                leido: ExtractoLeido(
                    extracto: DatosDemo.extracto(de: nomina.nucleo, movimientos: movimientos.map(\.nucleo)),
                    nombreArchivo: "extracto-\(mes).n43", formato: "Norma 43"),
                cuentaID: nomina.id, revisando: revisando)
        }
    }
}

/// Un CSV inventado con cabeceras que la app no reconoce, para elegir a mano las columnas.
private struct CapturaAsignarColumnas: View {
    private static let csv = """
        Banco Azul;Cuenta 1234;;;
        Cuándo;Qué;Cuánto;Queda;Ref
        05/11/2026;SUPER SOL;-23,40;976,60;A1
        06/11/2026;GIMNASIO CENTRO;-35,00;941,60;A2
        07/11/2026;NOMINA;1.500,00;2.441,60;A3
        08/11/2026;CAFE;-1,50;2.440,10;A4
        """

    var body: some View {
        if let tabla = ExtractoCSV.porAsignar(texto: Self.csv) {
            NavigationStack {
                VistaAsignarColumnas(
                    archivo: ArchivoPorAsignar(
                        datos: Data(Self.csv.utf8), nombre: "extracto-ejemplo.csv", tabla: tabla, mapa: nil),
                    alElegir: { _ in })
            }
        }
    }
}

/// La cartera de la cuenta de inversión o la ficha de su ETF principal.
private struct CapturaCartera: View {
    let activo: Bool
    @Query private var cuentas: [CuentaGuardada]
    @Query private var activos: [ActivoGuardado]

    var body: some View {
        NavigationStack {
            if activo, let msci = activos.first(where: { $0.nombre == "MSCI World" }) {
                VistaActivo(activo: msci)
            } else if let inversion = cuentas.first(where: { $0.tipo == .inversion }) {
                VistaCartera(cuentaID: inversion.id)
            }
        }
    }
}

/// La cartera (o la ficha del MSCI World) después de pedir los precios a Yahoo Finance. Antes
/// borra los precios inventados de los datos de ejemplo para que la gráfica sea solo de precios
/// reales. La base de las capturas está en memoria: no toca nada guardado.
private struct CapturaPreciosEnVivo: View {
    let activo: Bool
    @Environment(\.modelContext) private var contexto
    @Query private var activos: [ActivoGuardado]
    @State private var listo = false

    var body: some View {
        Group {
            if listo {
                CapturaCartera(activo: activo)
            } else {
                ProgressView("Pidiendo precios…")
            }
        }
        .task {
            let msci = activos.first { $0.nombre == "MSCI World" }?.id
            for precio in contexto.leer(FetchDescriptor<PrecioGuardado>())
            where !activo || precio.activoID == msci {
                contexto.delete(precio)
            }
            await ServicioPrecios.actualizar(
                contexto: contexto, forzar: true, soloActivo: activo ? msci : nil, aunqueDesactivados: true)
            listo = true
        }
    }
}

/// Transacciones con la categoría Supermercado puesta en el filtro.
private struct CapturaMovimientosFiltrados: View {
    let mes: Mes
    @Query private var categorias: [CategoriaGuardada]

    var body: some View {
        VistaMovimientos(mes: mes, filtroCategoria: categorias.first { $0.nombre == "Supermercado" }?.id)
    }
}

/// Una pantalla abierta desde Inicio: así se ve con la flecha de volver.
private struct CapturaConAtras<Destino: View>: View {
    @ViewBuilder let destino: () -> Destino
    @State private var abierta = true

    var body: some View {
        NavigationStack {
            List {}
                .navigationTitle("Inicio")
                .navigationDestination(isPresented: $abierta, destination: destino)
        }
    }
}

/// El formulario del presupuesto de Supermercado, con su gasto medio.
private struct CapturaPresupuesto: View {
    @Query private var presupuestos: [PresupuestoGuardado]
    @Query private var categorias: [CategoriaGuardada]

    var body: some View {
        let supermercado = categorias.first { $0.nombre == "Supermercado" }?.id
        if let presupuesto = presupuestos.first(where: { $0.categoriaID == supermercado }) ?? presupuestos.first {
            FormularioPresupuesto(edicion: .editar(presupuesto))
        }
    }
}

/// La cuenta compartida el mes pasado (completo en los datos de ejemplo).
private struct CapturaCuentaCompartida: View {
    @Query private var cuentas: [CuentaGuardada]

    var body: some View {
        NavigationStack {
            if let conjunta = cuentas.first(where: \.compartida) {
                VistaCuentaCompartida(cuenta: conjunta, mes: Mes(contiene: .now).anterior)
            }
        }
    }
}

/// La cuenta Nómina el mes pasado, mes a mes.
private struct CapturaDetalleCuenta: View {
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]

    var body: some View {
        NavigationStack {
            if let nomina = cuentas.first(where: { !$0.compartida && $0.tipo != .inversion }) {
                VistaDetalleCuenta(cuenta: nomina, mes: Mes(contiene: .now).anterior)
            }
        }
    }
}

/// El formulario de la cuenta compartida, con sus tarjetas y el reparto.
/// La lista de bancos, con las entidades de las cuentas de ejemplo arriba.
private struct CapturaSelectorEntidad: View {
    let tipo: TipoCuenta
    var busqueda = ""
    @Query private var cuentas: [CuentaGuardada]
    @State private var seleccion = ""

    var body: some View {
        NavigationStack {
            SelectorDeEntidad(seleccion: $seleccion, tipo: tipo, usadas: cuentas.map(\.entidad), busqueda: busqueda)
        }
    }
}

private struct CapturaFormularioCuenta: View {
    @Query private var cuentas: [CuentaGuardada]

    var body: some View {
        if let conjunta = cuentas.first(where: \.compartida) {
            FormularioCuenta(cuenta: conjunta)
        }
    }
}

/// El ticket de Carrefour más reciente de los datos de ejemplo.
private struct CapturaTicket: View {
    @Query(sort: \TicketGuardado.fecha, order: .reverse) private var tickets: [TicketGuardado]

    var body: some View {
        NavigationStack {
            if let ticket = tickets.first(where: { $0.comercio == "Carrefour" }) ?? tickets.first {
                VistaTicket(guardado: ticket)
            }
        }
    }
}
#endif
