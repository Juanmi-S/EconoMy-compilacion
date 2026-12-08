import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 6.12: la configuración inicial recorre los pasos del Flujo y deja la app con las
/// cuentas, sus tarjetas y las categorías, lista para entrar en Inicio.
@MainActor
@Suite("Configuración inicial")
struct ConfiguracionInicialTests {
    private func momento(_ dia: Int, _ hora: Int) -> Date {
        Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: dia, hour: hora)) ?? .now
    }

    @Test("Los pasos van en el orden del Flujo y cada uno dice por dónde vas")
    func pasos() {
        #expect(PasoDeConfiguracion.allCases == [
            .bienvenida, .seguridad, .cuentas, .tarjetas, .categorias, .inteligencia, .copia, .atajo,
        ])
        #expect(PasoDeConfiguracion.allCases.map(\.titulo) == [
            "EconoMy", "Face ID", "Tus cuentas", "Tus tarjetas", "Categorías", "Apple Intelligence",
            "Copia de seguridad", "Apple Pay automático",
        ])
        #expect(PasoDeConfiguracion.bienvenida.lugar == nil)
        #expect(PasoDeConfiguracion.seguridad.lugar == "Paso 1 de 7")
        #expect(PasoDeConfiguracion.atajo.lugar == "Paso 7 de 7")

        #expect(PasoDeConfiguracion.bienvenida.anterior == nil)
        #expect(PasoDeConfiguracion.bienvenida.siguiente == .seguridad)
        #expect(PasoDeConfiguracion.copia.siguiente == .atajo)
        #expect(PasoDeConfiguracion.atajo.anterior == .copia)
        // Tras el último se entra en Inicio.
        #expect(PasoDeConfiguracion.atajo.siguiente == nil)
    }

    @Test("Para seguir hace falta una cuenta con nombre y un saldo que se entienda")
    func cuentasValidas() {
        let buena = CuentaPropuesta(nombre: "Nómina", entidad: "Banco Azul", tipo: .corriente, saldo: "1.250,30")
        let sinSaldo = CuentaPropuesta(nombre: "Ahorro", entidad: "", tipo: .remunerada)
        let sinNombre = CuentaPropuesta(nombre: "  ", entidad: "", tipo: .corriente)
        let saldoRaro = CuentaPropuesta(nombre: "Otra", entidad: "", tipo: .corriente, saldo: "mucho")
        let apagadaYRota = CuentaPropuesta(incluir: false, nombre: "", entidad: "", tipo: .corriente, saldo: "mucho")

        #expect(ConfiguracionInicial.sonValidas([buena, sinSaldo]))
        // Lo que no se va a usar no estorba.
        #expect(ConfiguracionInicial.sonValidas([buena, apagadaYRota]))
        #expect(!ConfiguracionInicial.sonValidas([]))
        #expect(!ConfiguracionInicial.sonValidas([apagadaYRota]))
        #expect(!ConfiguracionInicial.sonValidas([buena, sinNombre]))
        #expect(!ConfiguracionInicial.sonValidas([buena, saldoRaro]))
    }

    @Test("Las tarjetas son de las cuentas que se usan y no son efectivo, y los dígitos son cuatro o ninguno")
    func tarjetas() {
        let nomina = CuentaPropuesta(nombre: "Nómina", entidad: "", tipo: .corriente, tarjeta: "Débito", ultimos4: "1234")
        let efectivo = CuentaPropuesta(nombre: "Cartera", entidad: "", tipo: .efectivo, ultimos4: "12")
        let apagada = CuentaPropuesta(incluir: false, nombre: "Vieja", entidad: "", tipo: .corriente, ultimos4: "12")
        let aMedias = CuentaPropuesta(nombre: "Ahorro", entidad: "", tipo: .remunerada, ultimos4: "12")

        #expect(ConfiguracionInicial.conTarjeta([nomina, efectivo, apagada]).map(\.nombre) == ["Nómina"])
        #expect(ConfiguracionInicial.tarjetasValidas([nomina, efectivo, apagada]))
        #expect(!ConfiguracionInicial.tarjetasValidas([nomina, aMedias]))
    }

    @Test("Cada cuenta se crea con su saldo, el instante al que se refiere y su tarjeta")
    func cuentasCreadas() {
        let ahora = momento(5, 12)
        let propuestas = [
            CuentaPropuesta(
                nombre: " Nómina ", entidad: "Banco Azul", tipo: .corriente, saldo: "1250,306",
                fechaSaldo: ahora, tarjeta: " Débito ", ultimos4: "1234"),
            CuentaPropuesta(
                nombre: "Ahorro", entidad: "Banco Azul", tipo: .remunerada, saldo: "3000", fechaSaldo: momento(1, 9)),
            CuentaPropuesta(nombre: "Cartera", entidad: "Banco Azul", tipo: .efectivo, tarjeta: "No va"),
            CuentaPropuesta(incluir: false, nombre: "Vieja", entidad: "", tipo: .corriente, saldo: "99"),
        ]

        let cuentas = ConfiguracionInicial.cuentas(de: propuestas, ahora: ahora)
        #expect(cuentas.map(\.nombre) == ["Nómina", "Ahorro", "Cartera"])

        // Fechado hoy: el saldo de este momento. Redondeado a céntimos.
        #expect(cuentas[0].saldoInicial == Decimal(string: "1250.31"))
        #expect(cuentas[0].fechaSaldoInicial == ahora)
        #expect(cuentas[0].tarjetas == [Tarjeta(nombre: "Débito", ultimos4: "1234")])

        // Fechado otro día: a cierre de ese día.
        #expect(cuentas[1].saldoInicial == Decimal(3000))
        #expect(cuentas[1].fechaSaldoInicial == momento(2, 0).addingTimeInterval(-1))
        #expect(cuentas[1].tarjetas.isEmpty)

        // El efectivo no tiene banco ni tarjeta, y sin saldo escrito empieza en cero.
        #expect(cuentas[2].entidad.isEmpty)
        #expect(cuentas[2].tarjetas.isEmpty)
        #expect(cuentas[2].saldoInicial == Decimal(0))
    }

    @Test("Las categorías apagadas se crean ocultas, y tiene que quedar una de gastos y una de ingresos")
    func categorias() throws {
        let iniciales = Categoria.iniciales()
        let viajes = try #require(iniciales.first { $0.nombre == "Viajes" })
        let ingresos = Set(iniciales.filter { $0.grupo == .ingresos }.map(\.id))
        let gastos = Set(iniciales.filter { $0.grupo != .ingresos }.map(\.id))

        let creadas = ConfiguracionInicial.categorias(iniciales, ocultas: [viajes.id])
        #expect(creadas.map(\.id) == iniciales.map(\.id))
        #expect(creadas.filter(\.oculta).map(\.nombre) == ["Viajes"])

        #expect(ConfiguracionInicial.quedanCategorias(iniciales, ocultas: []))
        #expect(ConfiguracionInicial.quedanCategorias(iniciales, ocultas: [viajes.id]))
        #expect(!ConfiguracionInicial.quedanCategorias(iniciales, ocultas: ingresos))
        #expect(!ConfiguracionInicial.quedanCategorias(iniciales, ocultas: gastos))
    }

    @Test("Al terminar quedan guardadas las cuentas, en orden, con el patrimonio de partida")
    func alTerminar() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let ahora = momento(5, 12)
        let iniciales = Categoria.iniciales()
        let viajes = try #require(iniciales.first { $0.nombre == "Viajes" })
        let propuestas = [
            CuentaPropuesta(nombre: "Nómina", entidad: "Banco Azul", tipo: .corriente, saldo: "1.250,30", tarjeta: "Débito"),
            CuentaPropuesta(nombre: "Ahorro", entidad: "Banco Azul", tipo: .remunerada, saldo: "3000"),
        ]

        #expect(ConfiguracionInicial.crear(
            cuentas: propuestas, categorias: iniciales, ocultas: [viajes.id], ahora: ahora, en: contexto))

        let lectura = ModelContext(contexto.container)
        let guardadas = try lectura.fetch(FetchDescriptor<CuentaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        #expect(guardadas.map(\.nombre) == ["Nómina", "Ahorro"])
        #expect(guardadas.first?.tarjetas == [Tarjeta(nombre: "Débito")])
        let patrimonio = Saldos.patrimonioNeto(cuentas: guardadas.map(\.nucleo), movimientos: [], al: ahora)
        #expect(patrimonio == Decimal(string: "4250.30"))

        let categorias = try lectura.fetch(FetchDescriptor<CategoriaGuardada>())
        #expect(categorias.count == iniciales.count)
        #expect(categorias.filter(\.oculta).map(\.nombre) == ["Viajes"])
    }

    @Test("Si ya había categorías, no se duplican")
    func sinDuplicarCategorias() throws {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let yaEstaban = Categoria.iniciales()
        for categoria in yaEstaban.prefix(3) {
            contexto.insert(CategoriaGuardada(categoria))
        }
        try contexto.save()

        let propuestas = [CuentaPropuesta(nombre: "Nómina", entidad: "", tipo: .corriente)]
        #expect(ConfiguracionInicial.crear(
            cuentas: propuestas, categorias: Categoria.iniciales(), ocultas: [], ahora: momento(5, 12), en: contexto))

        let categorias = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())
        #expect(categorias.count == 3)
        #expect(try contexto.fetch(FetchDescriptor<CuentaGuardada>()).count == 1)
    }

    @Test("Una prueba que empieza por la configuración arranca sin datos de ejemplo")
    func sinDatosDeEjemplo() {
        #expect(ModoArranque.pruebas.conDatosDeEjemplo(configurada: true))
        #expect(!ModoArranque.pruebas.conDatosDeEjemplo(configurada: false))
        #expect(ModoArranque.capturas("configuracion").conDatosDeEjemplo(configurada: false))
        #expect(!ModoArranque.normal.conDatosDeEjemplo(configurada: true))
        #expect(!ModoArranque.anfitrion.conDatosDeEjemplo(configurada: true))
    }
}
