import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 6.2 (B3): los traspasos que encuentra la importación. Los que solo coinciden en
/// importe y fechas se proponen al revisar y se enlazan si el usuario lo confirma; y
/// cualquiera enlazado se puede soltar con «No es un traspaso».
@MainActor
@Suite("Traspasos que encuentra la importación")
struct TraspasosEncontradosTests {
    private let contenedor = Almacen.crearContenedor(enMemoria: true)
    private let banco = Cuenta(nombre: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: TraspasosEncontradosTests.dia(1))
    private let ahorro = Cuenta(nombre: "Ahorro", tipo: .remunerada, fechaSaldoInicial: TraspasosEncontradosTests.dia(1))
    private let conjunta = Cuenta(nombre: "Conjunta", fechaSaldoInicial: TraspasosEncontradosTests.dia(1), compartida: true)
    private let noviembre = Mes(año: 2026, numero: 11)

    nonisolated private static func dia(_ numero: Int) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: numero, hour: 12)) ?? .now
    }

    private func linea(_ dia: Int, _ importe: Decimal, _ concepto: String, en cuenta: Cuenta) -> Movimiento {
        Movimiento(
            fecha: Self.dia(dia), importe: importe, conceptoOriginal: concepto, origen: .importacion,
            estado: .porRevisar, cuentaID: cuenta.id)
    }

    /// Un almacén con las tres cuentas y lo que ya estaba guardado.
    private func baseDeDatos(con guardados: [Movimiento]) throws -> ModelContext {
        let contexto = ModelContext(contenedor)
        for (orden, cuenta) in [banco, ahorro, conjunta].enumerated() {
            contexto.insert(CuentaGuardada(cuenta, orden: orden))
        }
        for movimiento in guardados { contexto.insert(MovimientoGuardado(movimiento)) }
        try contexto.save()
        return contexto
    }

    private func guardados(_ contexto: ModelContext) throws -> [MovimientoGuardado] {
        try contexto.fetch(FetchDescriptor<MovimientoGuardado>())
    }

    private func delMes(_ contexto: ModelContext) throws -> (gastos: Decimal, ingresos: Decimal) {
        let resumen = CalculadoraDelMes.resumen(de: noviembre, movimientos: try guardados(contexto).map(\.nucleo))
        return (resumen.gastos, resumen.ingresos)
    }

    /// Lo que hace la pantalla de revisión con una importación de líneas nuevas.
    private func revisar(
        _ nuevos: [Movimiento], confirmando confirmados: Set<ParDeTransferencia> = [], en contexto: ModelContext
    ) throws -> (revisada: ImportacionRevisada, traspasos: TraspasosEncontrados) {
        let conciliacion = Conciliacion(nuevos: nuevos, emparejados: [], dudosas: [], repetidas: 0)
        return VistaRevisarImportacion.loQueSeGuarda(
            conciliacion, mismas: [], traspasosConfirmados: confirmados,
            existentes: try guardados(contexto).map(\.nucleo), cuentas: [banco, ahorro, conjunta])
    }

    // MARK: «No es un traspaso»

    @Test("«No es un traspaso» devuelve las dos a gastos e ingresos, y no se vuelven a enlazar ni a proponer")
    func noEsUnTraspaso() throws {
        let salida = linea(3, -300, "TRANSFERENCIA A AHORRO", en: banco)
        let contexto = try baseDeDatos(con: [salida])
        let entrada = linea(4, 300, "TRANSFERENCIA DE LUIS", en: ahorro)

        // Al importar se enlazan solas: la salida nombra la otra cuenta («Ahorro»).
        let primera = try revisar([entrada], en: contexto)
        #expect(primera.traspasos.seguros == [ParDeTransferencia(salida: salida.id, entrada: entrada.id)])
        try Importador.guardar(primera.revisada, en: contexto)
        var totales = try delMes(contexto)
        #expect(totales.gastos == 0)
        #expect(totales.ingresos == 0)

        // Pero no eran un traspaso: la entrada era de otra persona.
        let laSalida = try #require(try guardados(contexto).first { $0.id == salida.id })
        #expect(Traspasos.pareja(de: laSalida, en: contexto)?.id == entrada.id)
        #expect(Traspasos.descartar(laSalida, en: contexto))

        let lectura = ModelContext(contenedor)
        let sueltos = try guardados(lectura)
        #expect(sueltos.count == 2)
        #expect(sueltos.allSatisfy { $0.transferenciaPar == nil })
        #expect(sueltos.first { $0.id == salida.id }?.traspasoDescartado == entrada.id)
        #expect(sueltos.first { $0.id == entrada.id }?.traspasoDescartado == salida.id)
        totales = try delMes(lectura)
        #expect(totales.gastos == 300)
        #expect(totales.ingresos == 300)

        // Llega otro extracto: ni se enlazan solas ni se vuelven a proponer.
        let otra = linea(6, Decimal(-1250) / 100, "COMPRA SUPER LA PLAZA", en: ahorro)
        let segunda = try revisar([otra], en: contexto)
        #expect(segunda.traspasos == TraspasosEncontrados())
        try Importador.guardar(segunda.revisada, en: contexto)
        #expect(try guardados(contexto).allSatisfy { $0.transferenciaPar == nil })
        let buscados = Transferencias.buscar(try guardados(contexto).map(\.nucleo), cuentas: [banco, ahorro, conjunta])
        #expect(buscados == TraspasosEncontrados())
        totales = try delMes(contexto)
        #expect(totales.gastos == Decimal(31250) / 100)
        #expect(totales.ingresos == 300)
    }

    @Test("Se puede soltar desde cualquiera de los dos lados, y lo que no es un traspaso no se toca")
    func desdeLaEntrada() throws {
        let idSalida = UUID()
        let idEntrada = UUID()
        var salida = linea(3, -80, "TRASPASO", en: banco)
        salida.id = idSalida
        salida.transferenciaPar = idEntrada
        var entrada = linea(3, 80, "TRASPASO", en: ahorro)
        entrada.id = idEntrada
        entrada.transferenciaPar = idSalida
        let compra = linea(5, -20, "COMPRA SUPER LA PLAZA", en: banco)
        let contexto = try baseDeDatos(con: [salida, entrada, compra])

        let laCompra = try #require(try guardados(contexto).first { $0.id == compra.id })
        #expect(!Traspasos.descartar(laCompra, en: contexto))
        #expect(Traspasos.pareja(de: laCompra, en: contexto) == nil)
        #expect(laCompra.traspasoDescartado == nil)

        let laEntrada = try #require(try guardados(contexto).first { $0.id == idEntrada })
        #expect(Traspasos.descartar(laEntrada, en: contexto))
        let laSalida = try #require(try guardados(contexto).first { $0.id == idSalida })
        #expect(laEntrada.transferenciaPar == nil && laSalida.transferenciaPar == nil)
        #expect(laEntrada.traspasoDescartado == idSalida)
        #expect(laSalida.traspasoDescartado == idEntrada)
        let totales = try delMes(contexto)
        #expect(totales.gastos == 100)
        #expect(totales.ingresos == 80)
    }

    @Test("Si el otro lado ya no existe, la que queda se suelta igual")
    func sinPareja() throws {
        let perdida = UUID()
        var salida = linea(3, -80, "TRASPASO", en: banco)
        salida.transferenciaPar = perdida
        let contexto = try baseDeDatos(con: [salida])
        let laSalida = try #require(try guardados(contexto).first)
        #expect(Traspasos.pareja(de: laSalida, en: contexto) == nil)
        #expect(Traspasos.descartar(laSalida, en: contexto))
        #expect(laSalida.transferenciaPar == nil)
        #expect(try delMes(contexto).gastos == 80)
    }

    // MARK: Sugerencias al revisar la importación

    @Test("Un traspaso que solo se propone no se enlaza si no se confirma")
    func sinConfirmar() throws {
        let salida = linea(10, -400, "ORDEN DE PAGO", en: banco)
        let contexto = try baseDeDatos(con: [salida])
        let entrada = linea(11, 400, "ABONO", en: ahorro)
        let par = ParDeTransferencia(salida: salida.id, entrada: entrada.id)

        let revision = try revisar([entrada], en: contexto)
        #expect(revision.traspasos.sugeridos == [par])
        #expect(revision.traspasos.seguros.isEmpty)
        #expect(revision.revisada.traspasos.isEmpty)

        #expect(try Importador.guardar(revision.revisada, en: contexto) == 1)
        #expect(try guardados(contexto).allSatisfy { $0.transferenciaPar == nil })
        let totales = try delMes(contexto)
        #expect(totales.gastos == 400)
        #expect(totales.ingresos == 400)
    }

    @Test("Confirmado al revisar, queda enlazado y deja de contar como gasto y como ingreso")
    func confirmado() throws {
        let salida = linea(10, -400, "ORDEN DE PAGO", en: banco)
        let contexto = try baseDeDatos(con: [salida])
        let entrada = linea(11, 400, "ABONO", en: ahorro)
        let par = ParDeTransferencia(salida: salida.id, entrada: entrada.id)

        let revision = try revisar([entrada], confirmando: [par], en: contexto)
        #expect(revision.revisada.traspasos == [par])
        try Importador.guardar(revision.revisada, en: contexto)

        let lectura = ModelContext(contenedor)
        let leidos = try guardados(lectura)
        #expect(leidos.first { $0.id == salida.id }?.transferenciaPar == entrada.id)
        #expect(leidos.first { $0.id == entrada.id }?.transferenciaPar == salida.id)
        #expect(leidos.allSatisfy { !$0.traspasoManual })
        let totales = try delMes(lectura)
        #expect(totales.gastos == 0)
        #expect(totales.ingresos == 0)

        // Y si al final no lo era, se suelta como cualquier otro.
        let laEntrada = try #require(try guardados(contexto).first { $0.id == entrada.id })
        #expect(Traspasos.lados(de: laEntrada, en: contexto) == nil)
        #expect(Traspasos.descartar(laEntrada, en: contexto))
        #expect(try delMes(contexto).gastos == 400)
    }

    @Test("Una confirmación que ya no vale no enlaza nada: otra pareja, o una cuenta compartida")
    func confirmacionQueNoVale() throws {
        let salida = linea(10, -400, "ORDEN DE PAGO", en: banco)
        let aportacion = linea(10, -250, "ORDEN DE PAGO", en: banco)
        let contexto = try baseDeDatos(con: [salida, aportacion])
        let entrada = linea(11, 400, "ABONO", en: ahorro)
        let enLaConjunta = linea(11, 250, "ABONO", en: conjunta)

        // Lo que entra en la cuenta compartida no se propone como traspaso...
        let revision = try revisar([entrada, enLaConjunta], en: contexto)
        #expect(revision.traspasos.sugeridos == [ParDeTransferencia(salida: salida.id, entrada: entrada.id)])

        // ...y aunque llegara confirmado, no se enlaza. Tampoco una pareja inventada.
        var revisada = revision.revisada
        revisada.traspasos = [
            ParDeTransferencia(salida: aportacion.id, entrada: enLaConjunta.id),
            ParDeTransferencia(salida: UUID(), entrada: entrada.id),
        ]
        try Importador.guardar(revisada, en: contexto)
        #expect(try guardados(contexto).count == 4)
        #expect(try guardados(contexto).allSatisfy { $0.transferenciaPar == nil })
    }

    @Test("Una posible repetida que se reconoce como un pago que ya estaba no se propone además como traspaso")
    func repetidaReconocida() throws {
        let salida = linea(10, -400, "ORDEN DE PAGO", en: banco)
        let yaApuntada = Movimiento(
            fecha: Self.dia(11), importe: 400, comercio: "Devolución", origen: .manual, cuentaID: ahorro.id)
        let contexto = try baseDeDatos(con: [salida])
        let nueva = linea(11, 400, "ABONO", en: ahorro)
        let dudosa = PosibleRepetida(
            movimientoID: yaApuntada.id, linea: LineaExtracto(fecha: Self.dia(11), importe: 400, concepto: "ABONO"),
            dias: 0, nuevo: nueva)
        let conciliacion = Conciliacion(nuevos: [], emparejados: [], dudosas: [dudosa], repetidas: 0)
        let existentes = try guardados(contexto).map(\.nucleo)

        let comoNueva = VistaRevisarImportacion.loQueSeGuarda(
            conciliacion, mismas: [], traspasosConfirmados: [], existentes: existentes, cuentas: [banco, ahorro])
        #expect(comoNueva.traspasos.sugeridos == [ParDeTransferencia(salida: salida.id, entrada: nueva.id)])

        let reconocida = VistaRevisarImportacion.loQueSeGuarda(
            conciliacion, mismas: [dudosa.id],
            traspasosConfirmados: [ParDeTransferencia(salida: salida.id, entrada: nueva.id)],
            existentes: existentes, cuentas: [banco, ahorro])
        #expect(reconocida.traspasos == TraspasosEncontrados())
        #expect(reconocida.revisada.crear.isEmpty)
        #expect(reconocida.revisada.traspasos.isEmpty)
    }
}
