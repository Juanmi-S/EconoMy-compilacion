import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 8.1: lo que tarda cada pantalla con 10.000 transacciones (la cifra del PRD) y con
/// 20.000, y lo que tarda importar 300 y 5000 líneas. Cada paso tiene su objetivo para el
/// iPhone (`MedidorDeRendimiento.Paso.objetivo`). Aquí corre una compilación de depuración en
/// el simulador de una máquina compartida, que va más despacio y a trompicones: el tope es el
/// triple. En el iPhone se mide con el mismo código, desde Ajustes → Diagnóstico.
///
/// El listón es 10.000 transacciones, unos diez años de uso (decisión del dueño, 7 de diciembre
/// de 2026): con esa cantidad cada paso tiene que cumplir su tope. Con 20.000 se mide y se
/// apunta en el registro, pero no cuenta como fallo; se mirará en el iPhone.
///
/// Van en serie para que una tanda no robe tiempo a la otra.
@MainActor
@Suite("Rendimiento de las pantallas", .serialized)
struct RendimientoDePantallasTests {
    /// Cuántas veces el objetivo del iPhone puede tardar un paso en el simulador.
    static let margen: Double = 3
    /// Hasta cuántas transacciones se exige el tope.
    static let liston = 10_000

    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now

    @Test("Con 10.000 transacciones cada pantalla tarda menos que su tope; con 20.000 se mide", arguments: [10_000, 20_000])
    func pantallas(cantidad: Int) async {
        let informe = await MedidorDeRendimiento.medir(cantidad: cantidad, hoy: hoy)

        // Los tiempos quedan anotados en el registro de la tanda, pase o no.
        var lineas = informe.medidas.map { medida in
            let tope = medida.objetivo.map { " (tope \(Self.conDecimales($0 * Self.margen)) s)" } ?? ""
            return "RENDIMIENTO \(cantidad) · \(medida.nombre): \(Self.conDecimales(medida.segundos)) s\(tope)"
        }
        // En qué se va «Abrir Inicio»: información, sin tope.
        for trozo in informe.trozosDeInicio {
            lineas.append("RENDIMIENTO \(cantidad) · Abrir Inicio, trozo «\(trozo.nombre)»: \(Self.conDecimales(trozo.segundos)) s")
        }
        lineas.append(
            "RENDIMIENTO \(cantidad) · del mes: \(informe.delMes) · encontradas: \(informe.encontradas)"
                + " · importadas: \(informe.importadas)")
        FileHandle.standardError.write(Data((lineas.joined(separator: "\n") + "\n").utf8))

        // Abrir Inicio se parte en sus trozos (la lectura la mide el medidor; lo demás, el cálculo).
        #expect(informe.trozosDeInicio.map(\.nombre) == ["Leer de la base de datos", "Pasar al núcleo", "Firma", "Cálculo"])
        #expect(informe.trozosDeInicio.allSatisfy { $0.objetivo == nil && $0.segundos >= 0 })

        // Se han hecho todos los pasos, y ninguno ha fallado.
        #expect(informe.medidas.map(\.nombre) == MedidorDeRendimiento.Paso.allCases.map(\.rawValue))

        for medida in informe.medidas where cantidad <= Self.liston {
            guard let objetivo = medida.objetivo else { continue }
            #expect(
                medida.segundos < objetivo * Self.margen,
                "«\(medida.nombre)» con \(cantidad) transacciones ha tardado \(Self.conDecimales(medida.segundos)) s")
        }

        // Y se han hecho de verdad: hay transacciones este mes, la búsqueda encuentra las del
        // supermercado, las importaciones crean transacciones y el patrimonio sale de los datos.
        #expect(informe.delMes > 0)
        #expect(informe.delMes < cantidad / 10)
        #expect(informe.encontradas > informe.delMes)
        #expect(informe.importadas > 0)
        #expect(informe.patrimonio != 0)
        // Y las pantallas de Control, Cuentas y Metas calculan algo: pagos que se repiten
        // cada mes, los presupuestos y la meta que mete el medidor, y el saldo de las dos cuentas.
        #expect(informe.recurrentes > 0)
        #expect(informe.presupuestos > 0)
        #expect(informe.saldos == 2)
        #expect(informe.metas == 1)
    }

    @Test("Abrir Pagos recurrentes, Presupuestos, Cuentas y Metas tiene su objetivo, y volver a pintarlas, una décima")
    func objetivosDeLasPantallasDeControl() {
        typealias Paso = MedidorDeRendimiento.Paso
        for paso in [Paso.pagosRecurrentes, .presupuestos, .cuentas, .metas] {
            #expect(paso.objetivo == Paso.inicio.objetivo)
        }
        for paso in [Paso.repintarPagosRecurrentes, .repintarPresupuestos, .repintarCuentas, .repintarMetas] {
            #expect(paso.objetivo == Paso.repintarInicio.objetivo)
        }
    }

    @Test("Cada paso que hace una pantalla tiene objetivo; los que preparan los datos, no")
    func objetivos() {
        for paso in MedidorDeRendimiento.Paso.allCases {
            let prepara = paso == .generar || paso == .guardar
            #expect((paso.objetivo == nil) == prepara)
        }
        // El arranque del PRD: abrir los datos y pintar Inicio, en menos de 1 segundo entre los dos.
        let arranque = (MedidorDeRendimiento.Paso.abrirLosDatos.objetivo ?? 9) + (MedidorDeRendimiento.Paso.inicio.objetivo ?? 9)
        #expect(arranque <= 1)
        // Importar 300 líneas, en menos de 3 segundos (TRD).
        #expect(MedidorDeRendimiento.Paso.importar300.objetivo == 3)
    }

    @Test("Una medida dice si está dentro de su objetivo")
    func textoDelObjetivo() {
        let dentro = MedidorDeRendimiento.Medida(nombre: "Abrir Inicio", segundos: 0.42, objetivo: 0.7)
        #expect(dentro.textoDelObjetivo == "Dentro del objetivo (menos de 0,7 s).")
        let fuera = MedidorDeRendimiento.Medida(nombre: "Abrir Inicio", segundos: 0.9, objetivo: 0.7)
        #expect(fuera.textoDelObjetivo == "Por encima del objetivo (menos de 0,7 s).")
        #expect(MedidorDeRendimiento.Medida(nombre: "Generar", segundos: 1).textoDelObjetivo == nil)
    }

    @Test("La lista busca sin tildes en cualquier mes y, sin buscar, enseña solo el mes")
    func listaDeTransacciones() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let cuenta = Cuenta(nombre: "Nómina", fechaSaldoInicial: hoy)
        contexto.insert(CuentaGuardada(cuenta, orden: 0))
        func dia(_ mes: Int, _ numero: Int) -> Date {
            Calendar.madrid.date(from: DateComponents(year: 2026, month: mes, day: numero, hour: 12)) ?? hoy
        }
        let guardados = [
            Movimiento(fecha: dia(12, 3), importe: -12, comercio: "Cafetería Central", cuentaID: cuenta.id),
            Movimiento(fecha: dia(12, 3), importe: -40, comercio: "Super La Plaza", cuentaID: cuenta.id),
            Movimiento(fecha: dia(12, 1), importe: -9, comercio: "Panadería Trigo", cuentaID: cuenta.id),
            Movimiento(fecha: dia(10, 20), importe: -15, comercio: "Cafeteria del Puerto", nota: "desayuno", cuentaID: cuenta.id),
        ].map { MovimientoGuardado($0) }
        for guardado in guardados { contexto.insert(guardado) }
        try contexto.save()
        let diciembre = Mes(contiene: hoy)

        let delMes = ListaDeTransacciones.filtradas(
            guardados, mes: diciembre, busqueda: "  ", filtros: FiltrosDeMovimientos(), compartidas: [])
        #expect(delMes.map(\.comercio) == ["Cafetería Central", "Super La Plaza", "Panadería Trigo"])
        let dias = ListaDeTransacciones.porDias(delMes)
        #expect(dias.map(\.dia) == [dia(12, 3), dia(12, 1)].map { Calendar.madrid.startOfDay(for: $0) })
        #expect(dias.first?.movimientos.count == 2)

        let cafeterias = ListaDeTransacciones.filtradas(
            guardados, mes: diciembre, busqueda: "CAFETERIA", filtros: FiltrosDeMovimientos(), compartidas: [])
        #expect(cafeterias.map(\.comercio) == ["Cafetería Central", "Cafeteria del Puerto"])
        let conNota = ListaDeTransacciones.filtradas(
            guardados, mes: diciembre, busqueda: "puerto desayuno", filtros: FiltrosDeMovimientos(), compartidas: [])
        #expect(conNota.map(\.comercio) == ["Cafeteria del Puerto"])

        // Las de una cuenta compartida no salen si no se filtra por ella.
        let sinLaCompartida = ListaDeTransacciones.filtradas(
            guardados, mes: diciembre, busqueda: "", filtros: FiltrosDeMovimientos(), compartidas: [cuenta.id])
        #expect(sinLaCompartida.isEmpty)
        let filtrandoPorElla = ListaDeTransacciones.filtradas(
            guardados, mes: diciembre, busqueda: "", filtros: FiltrosDeMovimientos(cuenta: cuenta.id),
            compartidas: [cuenta.id])
        #expect(filtrandoPorElla.count == 3)
    }

    private static func conDecimales(_ segundos: Double) -> String {
        String(format: "%.3f", segundos)
    }
}
