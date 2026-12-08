import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 8.1: Presupuestos, Pagos recurrentes, Cuentas, Metas, el formulario de presupuesto y la
/// revisión de una importación guardan su cálculo en una `Memoria`. Aquí se comprueba lo que
/// importa: que la memoria nunca sirve un dato viejo (cambia una transacción, un límite, un
/// ajuste, un saldo de partida… y el resultado es el nuevo) y que con memoria sale lo mismo
/// que calculando directamente.
@MainActor
@Suite("Cálculos de las pantallas con memoria", .serialized)
struct CalculosConMemoriaTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12)) ?? .now

    private func dia(_ mes: Int, _ dia: Int, de año: Int = 2026) -> Date {
        Calendar.madrid.date(from: DateComponents(year: año, month: mes, day: dia, hour: 9)) ?? .now
    }

    private func contextoNuevo() -> ModelContext {
        ModelContext(Almacen.crearContenedor(enMemoria: true))
    }

    private func cobrar(
        _ comercio: String, _ importe: Decimal, el fecha: Date, en cuenta: Cuenta,
        categoria: UUID? = nil, _ contexto: ModelContext
    ) {
        contexto.insert(MovimientoGuardado(Movimiento(
            fecha: fecha, importe: importe, comercio: comercio, cuentaID: cuenta.id, categoriaID: categoria)))
    }

    // MARK: Presupuestos

    @Test("Presupuestos: un gasto nuevo, otro límite u otro mes cambian el resultado; con memoria sale lo mismo que directo")
    func presupuestos() throws {
        let contexto = contextoNuevo()
        let cuenta = Cuenta(nombre: "Banco Azul", entidad: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: dia(1, 1))
        contexto.insert(CuentaGuardada(cuenta))
        let categorias = Categoria.iniciales()
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        let deGasto = try #require(categorias.first { !$0.esIngreso && $0.padreID == nil })
        let presupuesto = PresupuestoGuardado(Presupuesto(categoriaID: deGasto.id, limite: 100))
        contexto.insert(presupuesto)
        cobrar("Tienda", -30, el: dia(12, 3), en: cuenta, categoria: deGasto.id, contexto)
        cobrar("Tienda", -10, el: dia(11, 3), en: cuenta, categoria: deGasto.id, contexto)
        try contexto.save()

        let memoria = Memoria<CalculosPresupuestos>()
        let diciembre = Mes(contiene: hoy)
        func calcular(_ mes: Mes) -> CalculosPresupuestos {
            CalculosPresupuestos.de(
                cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>()),
                movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()),
                categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()),
                presupuestos: contexto.leer(FetchDescriptor<PresupuestoGuardado>()),
                mes: mes, hoy: hoy, memoria: memoria)
        }
        func directo(_ mes: Mes) -> CalculosPresupuestos {
            CalculosPresupuestos(
                cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>()).map(\.nucleo),
                movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo),
                categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()).map(\.nucleo),
                presupuestos: contexto.leer(FetchDescriptor<PresupuestoGuardado>()).map(\.nucleo),
                mes: mes, hoy: hoy)
        }

        let primero = calcular(diciembre)
        #expect(primero.estados.first?.gastado == 30)
        #expect(primero.estados.first?.limite == 100)
        #expect(primero.primerMes == Mes(contiene: dia(11, 3)))
        // Sin cambiar nada, la segunda vez sale lo mismo.
        #expect(calcular(diciembre).estados == primero.estados)

        // Una transacción nueva.
        cobrar("Tienda", -20, el: dia(12, 4), en: cuenta, categoria: deGasto.id, contexto)
        try contexto.save()
        #expect(calcular(diciembre).estados.first?.gastado == 50)

        // Otro límite.
        presupuesto.limite = 200
        #expect(calcular(diciembre).estados.first?.limite == 200)

        // Otro mes.
        #expect(calcular(diciembre.anterior).estados.first?.gastado == 10)

        // Una transacción más antigua mueve el primer mes.
        cobrar("Tienda", -5, el: dia(8, 3), en: cuenta, categoria: deGasto.id, contexto)
        try contexto.save()
        #expect(calcular(diciembre).primerMes == Mes(contiene: dia(8, 3)))

        // En todos los casos, lo mismo que sin memoria.
        for mes in [diciembre, diciembre.anterior] {
            let conMemoria = calcular(mes)
            let sinMemoria = directo(mes)
            #expect(conMemoria.estados == sinMemoria.estados)
            #expect(conMemoria.primerMes == sinMemoria.primerMes)
        }
    }

    @Test("Formulario de presupuesto: lo gastado de media sigue a las transacciones y a la categoría, y sale lo mismo que directo")
    func gastoMedio() throws {
        let contexto = contextoNuevo()
        let cuenta = Cuenta(nombre: "Banco Azul", entidad: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: dia(1, 1))
        contexto.insert(CuentaGuardada(cuenta))
        let categorias = Categoria.iniciales()
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        let deGasto = categorias.filter { !$0.esIngreso && $0.padreID == nil }
        let comida = try #require(deGasto.first)
        let otra = try #require(deGasto.dropFirst().first)
        for mes in 6...11 { cobrar("Tienda", -100, el: dia(mes, 10), en: cuenta, categoria: comida.id, contexto) }
        try contexto.save()

        let memoria = Memoria<GastoMedio?>()
        func calcular(_ categoria: UUID) -> GastoMedio? {
            CalculosPresupuestos.gastoMedio(
                de: categoria, cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>()),
                movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()),
                categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()), hoy: hoy, memoria: memoria)
        }
        func directo(_ categoria: UUID) -> GastoMedio? {
            let datos = DatosDeControl(
                cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>()).map(\.nucleo),
                movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo),
                categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()).map(\.nucleo))
            return Presupuestos.gastoMedio(
                categoriaID: categoria, antesDe: Mes(contiene: hoy),
                movimientos: datos.personales, categorias: datos.categorias)
        }

        let antes = calcular(comida.id)
        #expect(antes?.media == 100)
        #expect(antes == directo(comida.id))

        // Un gasto grande en un mes ya cerrado sube la media.
        cobrar("Tienda", -400, el: dia(11, 20), en: cuenta, categoria: comida.id, contexto)
        try contexto.save()
        let despues = calcular(comida.id)
        #expect(despues != antes)
        #expect((despues?.media ?? 0) > 100)
        #expect(despues == directo(comida.id))

        // Otra categoría no se queda con la media de la anterior.
        #expect(calcular(otra.id) == directo(otra.id))
        #expect(calcular(otra.id) != despues)
    }

    // MARK: Pagos recurrentes

    @Test("Pagos recurrentes: un pago nuevo y descartar uno cambian el resultado; con memoria sale lo mismo que directo")
    func pagosRecurrentes() throws {
        let contexto = contextoNuevo()
        let cuenta = Cuenta(nombre: "Banco Azul", entidad: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: dia(1, 1))
        contexto.insert(CuentaGuardada(cuenta))
        for categoria in Categoria.iniciales() { contexto.insert(CategoriaGuardada(categoria)) }
        for mes in 6...11 {
            cobrar("Gimnasio Centro", -35, el: dia(mes, 20), en: cuenta, contexto)
            cobrar("Academia Norte", -60, el: dia(mes, 20), en: cuenta, contexto)
        }
        try contexto.save()

        let memoria = Memoria<CalculosRecurrentes>()
        func calcular() -> CalculosRecurrentes {
            CalculosRecurrentes.de(
                cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>()),
                movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()),
                categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()),
                ajustes: contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>()), hoy: hoy, memoria: memoria)
        }
        func directo() -> CalculosRecurrentes {
            CalculosRecurrentes(
                cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>()).map(\.nucleo),
                movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo),
                categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()).map(\.nucleo),
                ajustes: contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>()).map(\.nucleo), hoy: hoy)
        }
        func comercios(_ calculos: CalculosRecurrentes) -> [String] {
            (calculos.grupos.suscripciones + calculos.grupos.recibos + calculos.grupos.ingresos).map(\.comercio).sorted()
        }

        let primero = calcular()
        #expect(comercios(primero) == ["Academia Norte", "Gimnasio Centro"])
        #expect(primero.descartados.isEmpty)
        #expect(comercios(calcular()) == comercios(primero))

        // Un pago que empieza a repetirse.
        for mes in 6...11 { cobrar("Seguro Hogar", -80, el: dia(mes, 12), en: cuenta, contexto) }
        try contexto.save()
        let conSeguro = calcular()
        #expect(comercios(conSeguro) == ["Academia Norte", "Gimnasio Centro", "Seguro Hogar"])
        #expect(conSeguro.detectados.count == 3)

        // Uno descartado deja de salir y pasa a la lista de descartados.
        let gimnasio = try #require(conSeguro.detectados.first { $0.comercio == "Gimnasio Centro" })
        #expect(PagosRecurrentes.descartar(gimnasio, ahora: hoy, en: contexto))
        let sinGimnasio = calcular()
        #expect(comercios(sinGimnasio) == ["Academia Norte", "Seguro Hogar"])
        #expect(sinGimnasio.descartados.map { $0.recurrente.comercio } == ["Gimnasio Centro"])
        #expect(sinGimnasio.detectados.count == 3)

        // Y recuperarlo lo devuelve.
        let ajusteDelDescarte = try #require(sinGimnasio.descartados.first?.ajuste.id)
        #expect(PagosRecurrentes.recuperar(ajusteDelDescarte, en: contexto))
        #expect(comercios(calcular()) == ["Academia Norte", "Gimnasio Centro", "Seguro Hogar"])

        // Lo mismo que sin memoria.
        let conMemoria = calcular()
        let sinMemoria = directo()
        #expect(conMemoria.detectados == sinMemoria.detectados)
        #expect(conMemoria.grupos == sinMemoria.grupos)
        #expect(conMemoria.descartados.map { $0.ajuste.id } == sinMemoria.descartados.map { $0.ajuste.id })
        #expect(conMemoria.porID == sinMemoria.porID)
    }

    // MARK: Cuentas

    @Test("Cuentas: una transacción nueva, otro saldo de partida o archivar una cuenta cambian los saldos; con memoria sale lo mismo que directo")
    func cuentas() throws {
        let contexto = contextoNuevo()
        let corriente = Cuenta(nombre: "Nómina", entidad: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: dia(1, 1))
        let ahorro = Cuenta(nombre: "Ahorro", entidad: "Banco Verde", saldoInicial: 5000, fechaSaldoInicial: dia(1, 1))
        let guardada = CuentaGuardada(corriente, orden: 0)
        contexto.insert(guardada)
        contexto.insert(CuentaGuardada(ahorro, orden: 1))
        cobrar("Tienda", -100, el: dia(11, 3), en: corriente, contexto)
        try contexto.save()

        let memoria = Memoria<CalculosCuentas>()
        func calcular() -> CalculosCuentas {
            CalculosCuentas.de(
                cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>()),
                movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()),
                activos: contexto.leer(FetchDescriptor<ActivoGuardado>()),
                operaciones: contexto.leer(FetchDescriptor<OperacionGuardada>()),
                precios: contexto.leer(FetchDescriptor<PrecioGuardado>()), hoy: hoy, memoria: memoria)
        }
        func directo() -> [UUID: Decimal] {
            let movimientos = contexto.leer(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo)
            let cuentas = contexto.leer(FetchDescriptor<CuentaGuardada>()).map(\.nucleo)
            return Dictionary(
                cuentas.map { ($0.id, Saldos.saldo(de: $0, movimientos: movimientos, al: hoy)) },
                uniquingKeysWith: { primero, _ in primero })
        }

        #expect(calcular().saldos[corriente.id] == 900)
        #expect(calcular().saldos[ahorro.id] == 5000)
        #expect(calcular().saldos == directo())

        // Una transacción nueva.
        cobrar("Tienda", -50, el: dia(12, 1), en: corriente, contexto)
        try contexto.save()
        #expect(calcular().saldos[corriente.id] == 850)
        #expect(calcular().saldos[ahorro.id] == 5000)

        // Otro saldo de partida.
        guardada.saldoInicial = 2000
        #expect(calcular().saldos[corriente.id] == 1850)
        #expect(calcular().saldos == directo())

        // Una transacción en la otra cuenta.
        cobrar("Intereses", 25, el: dia(12, 2), en: ahorro, contexto)
        try contexto.save()
        #expect(calcular().saldos[ahorro.id] == 5025)
        #expect(calcular().saldos[corriente.id] == 1850)
        #expect(calcular().saldos == directo())
    }

    @Test("Cuentas: una cuenta de inversión vale su efectivo más sus inversiones, igual que en Inicio")
    func cuentaDeInversionConCartera() throws {
        let contexto = contextoNuevo()
        let inversion = Cuenta(
            nombre: "Cuenta de inversión", entidad: "Banco Azul", tipo: .inversion,
            saldoInicial: 1200, fechaSaldoInicial: dia(1, 1))
        contexto.insert(CuentaGuardada(inversion, orden: 0))
        let activo = Activo(nombre: "Fondo A", tipo: .fondo, cuentaID: inversion.id)
        contexto.insert(ActivoGuardado(activo))
        contexto.insert(OperacionGuardada(Operacion(
            activoID: activo.id, fecha: dia(2, 1), tipo: .compra, cantidad: 10, precio: 20)))
        contexto.insert(PrecioGuardado(PrecioActivo(activoID: activo.id, fecha: dia(11, 30), valor: 50)))
        try contexto.save()

        let cuentas = contexto.leer(FetchDescriptor<CuentaGuardada>())
        let calculos = CalculosCuentas.de(
            cuentas: cuentas, movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()),
            activos: contexto.leer(FetchDescriptor<ActivoGuardado>()),
            operaciones: contexto.leer(FetchDescriptor<OperacionGuardada>()),
            precios: contexto.leer(FetchDescriptor<PrecioGuardado>()), hoy: hoy, memoria: Memoria<CalculosCuentas>())
        let cartera = DatosCartera(
            activos: contexto.leer(FetchDescriptor<ActivoGuardado>()).map(\.nucleo),
            operaciones: contexto.leer(FetchDescriptor<OperacionGuardada>()).map(\.nucleo),
            precios: contexto.leer(FetchDescriptor<PrecioGuardado>()).map(\.nucleo))
        let inicio = DatosInicio(
            cuentas: cuentas.map(\.nucleo), movimientos: [], categorias: [], cartera: cartera, hoy: hoy)

        let saldo = try #require(calculos.saldos[inversion.id])
        #expect(saldo == inicio.saldos[inversion.id])
        #expect(saldo > Decimal(1200))
    }

    @Test("Presupuestos: con la misma fracción va primero la categoría cuyo nombre va antes, siempre en el mismo orden")
    func presupuestosConLaMismaFraccion() throws {
        let categorias = Categoria.iniciales().filter { !$0.esIngreso && $0.padreID == nil }
        let ordenadas = categorias.sorted { $0.nombre.localizedStandardCompare($1.nombre) == .orderedAscending }
        let primera = try #require(ordenadas.first)
        let ultima = try #require(ordenadas.last)
        let deLaUltima = Presupuesto(categoriaID: ultima.id, limite: 100)
        let deLaPrimera = Presupuesto(categoriaID: primera.id, limite: 100)
        func estado(_ presupuesto: Presupuesto) -> EstadoPresupuesto {
            EstadoPresupuesto(presupuesto: presupuesto, mes: Mes(contiene: hoy), gastado: 0, diasRestantes: 10)
        }
        let uno = CalculosPresupuestos.ordenados([estado(deLaUltima), estado(deLaPrimera)], categorias: categorias)
        let otro = CalculosPresupuestos.ordenados([estado(deLaPrimera), estado(deLaUltima)], categorias: categorias)
        #expect(uno.map(\.presupuesto.id) == [deLaPrimera.id, deLaUltima.id])
        #expect(otro.map(\.presupuesto.id) == uno.map(\.presupuesto.id))

        // Mismo nombre de categoría: decide el identificador del presupuesto.
        let gemelo = Presupuesto(categoriaID: primera.id, limite: 100)
        let pareja = CalculosPresupuestos.ordenados([estado(deLaPrimera), estado(gemelo)], categorias: categorias)
        let alReves = CalculosPresupuestos.ordenados([estado(gemelo), estado(deLaPrimera)], categorias: categorias)
        #expect(pareja.map(\.presupuesto.id) == alReves.map(\.presupuesto.id))
    }

    // MARK: Metas

    @Test("Metas: lo ahorrado, la meta, la cuenta y los meses del fondo cambian el resultado; con memoria sale lo mismo que directo")
    func metas() throws {
        let contexto = contextoNuevo()
        let nomina = Cuenta(nombre: "Nómina", entidad: "Banco Azul", saldoInicial: 3000, fechaSaldoInicial: dia(1, 1))
        let hucha = Cuenta(nombre: "Hucha", entidad: "Banco Verde", saldoInicial: 1000, fechaSaldoInicial: dia(1, 1))
        contexto.insert(CuentaGuardada(nomina, orden: 0))
        let guardadaHucha = CuentaGuardada(hucha, orden: 1)
        contexto.insert(guardadaHucha)
        for categoria in Categoria.iniciales() { contexto.insert(CategoriaGuardada(categoria)) }
        for mes in 7...11 { cobrar("Súper", -200, el: dia(mes, 10), en: nomina, contexto) }
        let meta = MetaGuardada(Meta(nombre: "Viaje", objetivo: 4000, cuentaID: hucha.id))
        contexto.insert(meta)
        try contexto.save()

        let memoria = Memoria<CalculosMetas>()
        func calcular(fondo: String, meses: Int) -> CalculosMetas {
            CalculosMetas.de(
                cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)])),
                movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()),
                categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()),
                activos: contexto.leer(FetchDescriptor<ActivoGuardado>()),
                operaciones: contexto.leer(FetchDescriptor<OperacionGuardada>()),
                precios: contexto.leer(FetchDescriptor<PrecioGuardado>()),
                metas: contexto.leer(FetchDescriptor<MetaGuardada>()),
                cuentaFondo: fondo, mesesFondo: meses, hoy: hoy, memoria: memoria)
        }
        func directo(fondo: String, meses: Int) -> CalculosMetas {
            CalculosMetas(
                cuentas: contexto.leer(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)])).map(\.nucleo),
                movimientos: contexto.leer(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo),
                categorias: contexto.leer(FetchDescriptor<CategoriaGuardada>()).map(\.nucleo),
                cartera: DatosCartera(), metas: contexto.leer(FetchDescriptor<MetaGuardada>()).map(\.nucleo),
                cuentaFondo: nomina.id.uuidString == fondo ? nomina.id : nil, mesesFondo: meses, hoy: hoy)
        }
        let delFondo = nomina.id.uuidString

        let primero = calcular(fondo: delFondo, meses: 3)
        #expect(primero.fondo?.saldo == 2000)
        #expect(primero.fondo?.objetivoMeses == 3)
        #expect(primero.progresos[meta.id]?.ahorrado == 1000)
        let (conMemoria, sinMemoria) = (primero, directo(fondo: delFondo, meses: 3))
        #expect(conMemoria.fondo == sinMemoria.fondo)
        #expect(conMemoria.progresos == sinMemoria.progresos)

        // Entra dinero en la hucha de la meta.
        cobrar("Ingreso", 500, el: dia(12, 1), en: hucha, contexto)
        try contexto.save()
        #expect(calcular(fondo: delFondo, meses: 3).progresos[meta.id]?.ahorrado == 1500)

        // Otro saldo de partida en la hucha.
        guardadaHucha.saldoInicial = 2000
        #expect(calcular(fondo: delFondo, meses: 3).progresos[meta.id]?.ahorrado == 2500)

        // Otro objetivo en la meta.
        meta.objetivo = 9000
        #expect(calcular(fondo: delFondo, meses: 3).progresos[meta.id]?.meta.objetivo == 9000)

        // Gasta más la cuenta del fondo.
        cobrar("Súper", -300, el: dia(12, 2), en: nomina, contexto)
        try contexto.save()
        #expect(calcular(fondo: delFondo, meses: 3).fondo?.saldo == 1700)

        // Más meses de objetivo, y luego otra cuenta del fondo o ninguna.
        #expect(calcular(fondo: delFondo, meses: 6).fondo?.objetivoMeses == 6)
        #expect(calcular(fondo: "", meses: 6).fondo == nil)
        #expect(calcular(fondo: hucha.id.uuidString, meses: 6).fondo?.saldo == 2500)

        // En todos los casos, lo mismo que sin memoria.
        let final = calcular(fondo: delFondo, meses: 6)
        let esperado = directo(fondo: delFondo, meses: 6)
        #expect(final.fondo == esperado.fondo)
        #expect(final.progresos == esperado.progresos)
    }

    // MARK: Revisar una importación

    @Test("Revisar importación: los traspasos siguen a las líneas que se crean, no a los interruptores; con memoria sale lo mismo que directo")
    func traspasos() throws {
        let banco = Cuenta(nombre: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: dia(1, 1))
        let ahorro = Cuenta(nombre: "Ahorro", tipo: .remunerada, fechaSaldoInicial: dia(1, 1))
        let cuentas = [banco, ahorro]
        func linea(_ mes: Int, _ numero: Int, _ importe: Decimal, _ concepto: String, en cuenta: Cuenta) -> Movimiento {
            Movimiento(
                fecha: dia(mes, numero), importe: importe, conceptoOriginal: concepto, origen: .importacion,
                estado: .porRevisar, cuentaID: cuenta.id)
        }
        let primeraSalida = linea(11, 3, -300, "ORDEN DE PAGO", en: banco)
        let segundaSalida = linea(11, 10, -400, "ORDEN DE PAGO", en: banco)
        let existentes = [primeraSalida, segundaSalida]
        let primeraEntrada = linea(11, 4, 300, "ABONO", en: ahorro)
        let segundaEntrada = linea(11, 11, 400, "ABONO", en: ahorro)
        let primerPar = ParDeTransferencia(salida: primeraSalida.id, entrada: primeraEntrada.id)
        let segundoPar = ParDeTransferencia(salida: segundaSalida.id, entrada: segundaEntrada.id)
        let firma = Firma.de(existentes)
        let memoria = Memoria<TraspasosEncontrados>()

        func revisar(
            _ nuevos: [Movimiento], confirmados: Set<ParDeTransferencia> = [], conMemoria: Bool = true
        ) -> (revisada: ImportacionRevisada, traspasos: TraspasosEncontrados) {
            let conciliacion = Conciliacion(nuevos: nuevos, emparejados: [], dudosas: [], repetidas: 0)
            return VistaRevisarImportacion.loQueSeGuarda(
                conciliacion, mismas: [], traspasosConfirmados: confirmados, existentes: existentes, cuentas: cuentas,
                memoria: conMemoria ? memoria : nil, firmaDeExistentes: conMemoria ? firma : nil)
        }

        let primera = revisar([primeraEntrada])
        #expect(primera.traspasos.sugeridos == [primerPar])
        #expect(primera.revisada.traspasos.isEmpty)

        // Confirmar el traspaso no cambia lo encontrado, pero sí lo que se guarda.
        let confirmada = revisar([primeraEntrada], confirmados: [primerPar])
        #expect(confirmada.traspasos == primera.traspasos)
        #expect(confirmada.revisada.traspasos == [primerPar])

        // Si cambian las líneas que se crean, se buscan otra vez.
        let conLasDos = revisar([primeraEntrada, segundaEntrada])
        #expect(Set(conLasDos.traspasos.sugeridos) == [primerPar, segundoPar])
        let sinLaPrimera = revisar([segundaEntrada])
        #expect(sinLaPrimera.traspasos.sugeridos == [segundoPar])

        // En todos los casos, lo mismo que sin memoria.
        for nuevos in [[primeraEntrada], [primeraEntrada, segundaEntrada], [segundaEntrada]] {
            let conMemoria = revisar(nuevos, confirmados: [primerPar])
            let sinMemoria = revisar(nuevos, confirmados: [primerPar], conMemoria: false)
            #expect(conMemoria.traspasos == sinMemoria.traspasos)
            #expect(conMemoria.revisada == sinMemoria.revisada)
        }
    }
}
