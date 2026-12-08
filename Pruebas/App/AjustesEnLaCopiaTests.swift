import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// R-I3: la copia de seguridad lleva los ajustes de negocio que viven en `UserDefaults`
/// (fondo de emergencia, reparto objetivo, voz de Emy, columnas e importación, tarjetas
/// descartadas) y al restaurarla los deja puestos.
@MainActor
@Suite("Ajustes en la copia de seguridad (app)")
struct AjustesEnLaCopiaAppTests {
    private let cuenta = Cuenta(
        nombre: "Banco Azul", entidad: "Banco Azul", saldoInicial: 100,
        fechaSaldoInicial: Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)) ?? .now)
    private let mapa = MapaDeColumnas(fecha: 0, concepto: 1, importe: 2)

    private func preferencias() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "ajustes-copia-\(UUID().uuidString)"))
    }

    private func almacen(conLaCuenta: Bool) throws -> ModelContext {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        if conLaCuenta { contexto.insert(CuentaGuardada(cuenta, orden: 0)) }
        try contexto.save()
        return contexto
    }

    /// Un iPhone con todos los ajustes de negocio puestos.
    private func rellenar(_ ajustes: UserDefaults) throws {
        ajustes.set(cuenta.id.uuidString, forKey: FondoGuardado.claveCuenta)
        ajustes.set(9, forKey: FondoGuardado.claveMeses)
        ajustes.set("etf=0.9;cripto=0.1", forKey: RepartoObjetivo.clave)
        ajustes.set(VozEmy.animadora.rawValue, forKey: ServicioEmy.claveVoz)
        MapasDeColumnas.recordar(mapa, para: "fecha|concepto|importe", en: ajustes)
        let recordadas = ["csv|fecha|concepto|importe": cuenta.id.uuidString]
        ajustes.set(String(decoding: try JSONEncoder().encode(recordadas), as: UTF8.self), forKey: "cuentasDeExtracto")
        ajustes.set(["visa 1234"], forKey: TarjetasPendientes.claveDescartadas)
    }

    private func copiaConAjustes() throws -> CopiaDeSeguridad {
        let origen = try preferencias()
        try rellenar(origen)
        return try Copias.crear(contexto: try almacen(conLaCuenta: true), ajustes: origen)
    }

    @Test("Crear una copia recoge los ajustes de negocio")
    func crear() throws {
        let copia = try copiaConAjustes()
        let ajustes = try #require(copia.ajustes)

        #expect(ajustes.fondoCuentaID == cuenta.id)
        #expect(ajustes.fondoMeses == 9)
        #expect(ajustes.repartoObjetivo == ["etf": Decimal(string: "0.9") ?? 0, "cripto": Decimal(string: "0.1") ?? 0])
        #expect(ajustes.vozEmy == "animadora")
        #expect(ajustes.mapasDeColumnas == ["fecha|concepto|importe": mapa])
        #expect(ajustes.cuentasDeExtracto == ["csv|fecha|concepto|importe": cuenta.id])
        #expect(ajustes.tarjetasDescartadas == ["visa 1234"])
        try copia.validar()
    }

    @Test("Un iPhone sin ajustes da un bloque con todo en nil")
    func crearVacio() throws {
        let copia = try Copias.crear(contexto: try almacen(conLaCuenta: true), ajustes: try preferencias())
        #expect(copia.ajustes == AjustesDeLaApp())
    }

    @Test("Restaurar la copia en un iPhone vacío deja puestos los ajustes")
    func restaurar() throws {
        // Pasa por el archivo: lo que se guarda y se vuelve a leer.
        let copia = try CopiaDeSeguridad.decodificar(try copiaConAjustes().codificar())
        let destino = try preferencias()
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }

        try Copias.restaurar(copia, en: try almacen(conLaCuenta: false), red: red, ajustes: destino)

        #expect(destino.string(forKey: FondoGuardado.claveCuenta) == cuenta.id.uuidString)
        #expect(destino.integer(forKey: FondoGuardado.claveMeses) == 9)
        #expect(RepartoObjetivo.leer(destino.string(forKey: RepartoObjetivo.clave) ?? "")
            == [.etf: Decimal(string: "0.9") ?? 0, .cripto: Decimal(string: "0.1") ?? 0])
        #expect(destino.string(forKey: ServicioEmy.claveVoz) == "animadora")
        #expect(MapasDeColumnas.mapa(para: "fecha|concepto|importe", en: destino) == mapa)
        let recordadas = try JSONDecoder().decode(
            [String: String].self, from: Data((destino.string(forKey: "cuentasDeExtracto") ?? "").utf8))
        #expect(recordadas == ["csv|fecha|concepto|importe": cuenta.id.uuidString])
        #expect(TarjetasPendientes.descartadas(en: destino) == ["visa 1234"])
    }

    @Test("Restaurar una copia sin el bloque conserva los ajustes cuyas cuentas siguen existiendo")
    func copiaAntigua() throws {
        let destino = try preferencias()
        try rellenar(destino)
        let antes = AjustesDeNegocio.recoger(de: destino)
        let antigua = CopiaDeSeguridad(cuentas: [cuenta], categorias: [], movimientos: [])
        #expect(antigua.ajustes == nil)
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }

        try Copias.restaurar(antigua, en: try almacen(conLaCuenta: false), red: red, ajustes: destino)

        #expect(AjustesDeNegocio.recoger(de: destino) == antes)
        #expect(destino.integer(forKey: FondoGuardado.claveMeses) == 9)
        #expect(destino.string(forKey: ServicioEmy.claveVoz) == "animadora")
    }

    @Test("Un ajuste que apunta a una cuenta que no está en la copia se descarta")
    func referenciaRota() throws {
        // La copia lleva los ajustes, pero la cuenta del fondo y la recordada no están entre sus cuentas.
        let ajenas = AjustesDeLaApp(
            fondoCuentaID: UUID(), fondoMeses: 4, vozEmy: "chispa",
            cuentasDeExtracto: ["a": UUID()])
        let copia = CopiaDeSeguridad(cuentas: [], categorias: [], movimientos: [], ajustes: ajenas)
        let destino = try preferencias()
        destino.set(cuenta.id.uuidString, forKey: FondoGuardado.claveCuenta)
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }

        try Copias.restaurar(copia, en: try almacen(conLaCuenta: false), red: red, ajustes: destino)

        #expect(destino.object(forKey: FondoGuardado.claveCuenta) == nil)
        #expect(destino.object(forKey: "cuentasDeExtracto") == nil)
        // Lo que no apunta a ninguna cuenta se queda.
        #expect(destino.integer(forKey: FondoGuardado.claveMeses) == 4)
        #expect(destino.string(forKey: ServicioEmy.claveVoz) == "chispa")
    }

    @Test("Una voz o un tipo de activo desconocidos no se escriben")
    func valoresDesconocidos() throws {
        let raros = AjustesDeLaApp(repartoObjetivo: ["nada": 1], vozEmy: "inventada")
        let copia = CopiaDeSeguridad(cuentas: [], categorias: [], movimientos: [], ajustes: raros)
        let destino = try preferencias()
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }

        try Copias.restaurar(copia, en: try almacen(conLaCuenta: false), red: red, ajustes: destino)

        #expect(destino.object(forKey: ServicioEmy.claveVoz) == nil)
        #expect(destino.object(forKey: RepartoObjetivo.clave) == nil)
    }

    @Test("Deshacer la restauración devuelve también los ajustes de antes")
    func deshacer() throws {
        let destino = try preferencias()
        destino.set(5, forKey: FondoGuardado.claveMeses)
        destino.set("cercana", forKey: ServicioEmy.claveVoz)
        let contexto = try almacen(conLaCuenta: false)
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }

        try Copias.restaurar(try copiaConAjustes(), en: contexto, red: red, ajustes: destino)
        #expect(destino.integer(forKey: FondoGuardado.claveMeses) == 9)
        #expect(destino.string(forKey: ServicioEmy.claveVoz) == "animadora")

        try Copias.deshacerRestauracion(en: contexto, red: red, ajustes: destino)

        #expect(destino.integer(forKey: FondoGuardado.claveMeses) == 5)
        #expect(destino.string(forKey: ServicioEmy.claveVoz) == "cercana")
        #expect(destino.object(forKey: FondoGuardado.claveCuenta) == nil)
        #expect(destino.object(forKey: RepartoObjetivo.clave) == nil)
    }
}
