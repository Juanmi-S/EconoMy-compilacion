import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 6.3: deshacer una importación, con el almacén de verdad (en memoria). Importar y
/// deshacer tiene que dejarlo igual que antes.
@MainActor
@Suite("Deshacer una importación")
struct DeshacerImportacionAppTests {
    private let contenedor = Almacen.crearContenedor(enMemoria: true)
    private let banco = Cuenta(nombre: "Banco Azul", fechaSaldoInicial: DeshacerImportacionAppTests.dia(1))
    private let ahorro = Cuenta(nombre: "Ahorro", tipo: .remunerada, fechaSaldoInicial: DeshacerImportacionAppTests.dia(1))

    nonisolated private static func dia(_ numero: Int, hora: Int = 12) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 11, day: numero, hour: hora)) ?? .now
    }

    /// Lo que ya había: un pago con Apple Pay sin respaldo del banco y una salida hacia Ahorro.
    private var pago: Movimiento {
        Movimiento(
            id: Self.idPago, fecha: Self.dia(3, hora: 19), importe: Decimal(-4765) / 100, conceptoOriginal: "SUPER LA PLAZA",
            comercio: "Super La Plaza", origen: .applePay, estado: .porRevisar, cuentaID: banco.id)
    }

    private var salida: Movimiento {
        Movimiento(
            id: Self.idSalida, fecha: Self.dia(5), importe: -300, conceptoOriginal: "TRASPASO A AHORRO", origen: .manual,
            cuentaID: banco.id)
    }

    private static let idPago = UUID()
    private static let idSalida = UUID()

    private var delBanco: [LineaExtracto] {
        [
            LineaExtracto(fecha: Self.dia(1), importe: 1850, concepto: "NOMINA EMPRESA EJEMPLO SL"),
            LineaExtracto(fecha: Self.dia(4), importe: Decimal(-4765) / 100, concepto: "COMPRA TARJ. 5678 SUPER LA PLAZA"),
            LineaExtracto(fecha: Self.dia(6), importe: Decimal(-4890) / 100, concepto: "RECIBO LUZ DEL NORTE"),
        ]
    }

    private var delAhorro: [LineaExtracto] {
        [LineaExtracto(fecha: Self.dia(5), importe: 300, concepto: "TRASPASO RECIBIDO")]
    }

    private func baseDeDatos() throws -> ModelContext {
        let contexto = ModelContext(contenedor)
        contexto.insert(CuentaGuardada(banco, orden: 0))
        contexto.insert(CuentaGuardada(ahorro, orden: 1))
        contexto.insert(MovimientoGuardado(pago))
        contexto.insert(MovimientoGuardado(salida))
        try contexto.save()
        return contexto
    }

    private func movimientos(_ contexto: ModelContext) throws -> Set<Movimiento> {
        Set(try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo))
    }

    private func lotes(_ contexto: ModelContext) throws -> [LoteDeImportacion] {
        try contexto.fetch(FetchDescriptor<LoteGuardado>(sortBy: [SortDescriptor(\.fecha)])).map(\.nucleo)
    }

    /// Importa como lo hace la pantalla: concilia contra lo guardado y guarda lo revisado.
    @discardableResult
    private func importar(
        _ lineas: [LineaExtracto], en cuenta: Cuenta, archivo: String, dia: Int, contexto: ModelContext
    ) throws -> Int {
        let guardados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
        let conciliacion = Conciliador.conciliar(lineas, cuentaID: cuenta.id, existentes: guardados)
        return try Importador.guardar(
            conciliacion.revisada(), cuenta: cuenta.id, archivo: archivo, ahora: Self.dia(dia), en: contexto)
    }

    @Test("Importar y deshacer deja el almacén igual que antes")
    func igualQueAntes() throws {
        let contexto = try baseDeDatos()
        let antes = try movimientos(contexto)
        #expect(antes == [pago, salida])

        // Dos extractos: el del banco crea dos y respalda el pago; el de Ahorro trae la otra
        // mitad del traspaso, que se enlaza sola.
        #expect(try importar(delBanco, en: banco, archivo: "banco-noviembre.csv", dia: 10, contexto: contexto) == 2)
        #expect(try importar(delAhorro, en: ahorro, archivo: "ahorro-noviembre.csv", dia: 11, contexto: contexto) == 1)

        let importado = try movimientos(contexto)
        #expect(importado.count == 5)
        #expect(importado.first { $0.id == Self.idPago }?.banco != nil)
        #expect(importado.first { $0.id == Self.idSalida }?.transferenciaPar != nil)
        let apuntadas = try lotes(contexto)
        #expect(apuntadas.map(\.archivo) == ["banco-noviembre.csv", "ahorro-noviembre.csv"])
        #expect(apuntadas.map(\.creadas) == [2, 1])
        #expect(apuntadas.map(\.cuentaID) == [banco.id, ahorro.id])
        #expect(apuntadas[0].anteriores == [pago])
        #expect(apuntadas[1].anteriores == [salida])
        #expect(importado.filter { $0.lote == apuntadas[0].id }.count == 2)
        #expect(importado.filter { $0.lote == apuntadas[1].id }.count == 1)

        // Se deshacen las dos, la última primero.
        #expect(Importaciones.deshacer(apuntadas[1].id, en: contexto) == nil)
        #expect(try movimientos(contexto).count == 4)
        #expect(try movimientos(contexto).first { $0.id == Self.idSalida } == salida)
        #expect(Importaciones.deshacer(apuntadas[0].id, en: contexto) == nil)

        let lectura = ModelContext(contenedor)
        #expect(try movimientos(lectura) == antes)
        #expect(try lotes(lectura).isEmpty)
        #expect(Borrados.huerfanos(en: Borrador.datos(lectura)).isEmpty)
    }

    @Test("Da igual el orden en que se deshagan")
    func enOtroOrden() throws {
        let contexto = try baseDeDatos()
        let antes = try movimientos(contexto)
        try importar(delBanco, en: banco, archivo: "banco.csv", dia: 10, contexto: contexto)
        try importar(delAhorro, en: ahorro, archivo: "ahorro.csv", dia: 11, contexto: contexto)
        let apuntadas = try lotes(contexto)

        #expect(Importaciones.deshacer(apuntadas[0].id, en: contexto) == nil)
        #expect(Importaciones.deshacer(apuntadas[1].id, en: contexto) == nil)
        #expect(try movimientos(contexto) == antes)
        #expect(try lotes(contexto).isEmpty)
        // Y una que ya no está no se puede deshacer otra vez.
        #expect(Importaciones.deshacer(apuntadas[0].id, en: contexto) == .noExiste)
    }

    @Test("Lo que corregiste después en un pago que ya tenías se queda, y el extracto se puede volver a importar")
    func cambiosPosteriores() throws {
        let contexto = try baseDeDatos()
        try importar(delBanco, en: banco, archivo: "banco.csv", dia: 10, contexto: contexto)
        let lote = try #require(try lotes(contexto).first)

        let elPago = try #require(try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).first { $0.id == Self.idPago })
        elPago.nota = "Compra de la semana"
        elPago.estado = .confirmado
        try contexto.save()

        let efecto = Borrador.efecto(de: .importacion(lote.id), en: contexto)
        #expect(efecto.movimientos.count == 2)
        #expect(efecto.vuelvenASuRespaldo.map(\.movimientoID) == [Self.idPago])
        #expect(Importaciones.deshacer(lote.id, en: contexto) == nil)

        let queda = try #require(try movimientos(contexto).first { $0.id == Self.idPago })
        #expect(queda.nota == "Compra de la semana")
        #expect(queda.estado == .confirmado)
        #expect(queda.banco == nil)

        // Otra vez el mismo extracto: sale igual que la primera vez, sin nada repetido.
        let guardados = try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
        let conciliacion = Conciliador.conciliar(delBanco, cuentaID: banco.id, existentes: guardados)
        #expect(conciliacion.nuevos.count == 2)
        #expect(conciliacion.emparejados.map(\.movimientoID) == [Self.idPago])
        #expect(conciliacion.repetidas == 0)
    }

    @Test("Una importación que no crea ni cambia nada no deja rastro")
    func sinRastro() throws {
        let contexto = try baseDeDatos()
        try importar(delBanco, en: banco, archivo: "banco.csv", dia: 10, contexto: contexto)
        #expect(try lotes(contexto).count == 1)
        // El mismo archivo otra vez: todo repetido.
        #expect(try importar(delBanco, en: banco, archivo: "banco.csv", dia: 12, contexto: contexto) == 0)
        #expect(try lotes(contexto).count == 1)
    }

    @Test("Al borrar la cuenta se van también sus importaciones")
    func alBorrarLaCuenta() throws {
        let contexto = try baseDeDatos()
        try importar(delAhorro, en: ahorro, archivo: "ahorro.csv", dia: 11, contexto: contexto)
        #expect(try lotes(contexto).count == 1)
        #expect(Borrador.borrar(.cuenta(ahorro.id), en: contexto) == nil)
        #expect(try lotes(contexto).isEmpty)
        // La salida, que se había enlazado como traspaso, vuelve a ser un gasto normal.
        #expect(try movimientos(contexto) == [pago, salida])
    }

    @Test("Antes de deshacer se dice lo que va a pasar")
    func textos() {
        var efecto = EfectoDeBorrado()
        efecto.movimientos = [UUID(), UUID(), UUID()]
        efecto.vuelvenASuRespaldo = [RespaldoAnterior(movimientoID: UUID(), banco: nil)]
        #expect(Importaciones.aviso(efecto) == "Se borran las 3 transacciones que creó, aunque las hayas corregido después. "
            + "1 pago que ya tenías deja de estar respaldado por el banco. "
            + "No se puede recuperar: tendrías que volver a importar el extracto.")

        var vacia = EfectoDeBorrado()
        vacia.dejanDeSerTraspaso = [UUID()]
        #expect(Importaciones.aviso(vacia).hasPrefix("Ya no queda ninguna de las transacciones que creó. 1 transacción deja de ser un traspaso"))

        #expect(Importaciones.titulo(archivo: "") == "Extracto")
        #expect(Importaciones.titulo(archivo: "noviembre.csv") == "noviembre.csv")
        let detalle = Importaciones.detalle(fecha: Self.dia(10), cuenta: "Banco Azul", quedan: 1)
        #expect(detalle.hasSuffix(" · Banco Azul · 1 transacción"))
        #expect(Importaciones.detalle(fecha: Self.dia(10), cuenta: nil, quedan: 23).hasSuffix(" · 23 transacciones"))
    }
}
