import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Auditoría E3: «Deshacer» tiene que funcionar siempre, aunque los datos de antes no pasaran
/// hoy la validación de una copia ajena, y una copia antigua (sin bloque de ajustes) no puede
/// dejar ajustes apuntando a cuentas que ya no existen.
@MainActor
@Suite("Deshacer una restauración siempre se puede")
struct DeshacerRestauracionTests {
    private let dia = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12)) ?? .now

    private func preferencias() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "deshacer-\(UUID().uuidString)"))
    }

    private func copiaVacia() -> CopiaDeSeguridad {
        CopiaDeSeguridad(cuentas: [], categorias: [], movimientos: [])
    }

    private func comercios(_ contexto: ModelContext) throws -> [String] {
        try contexto.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.comercio).sorted()
    }

    @Test("Con un reparto fuera de rango en los ajustes, restaurar una copia vacía y deshacer devuelve la transacción")
    func repartoFueraDeRango() throws {
        let ajustes = try preferencias()
        // Una fracción de 1,5 (150 %): lo que dejaba guardar el formulario del reparto.
        ajustes.set("etf=1.5", forKey: RepartoObjetivo.clave)
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        contexto.insert(MovimientoGuardado(Movimiento(fecha: dia, importe: -5, comercio: "Bar Central")))
        try contexto.save()
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }

        try Copias.restaurar(copiaVacia(), en: contexto, red: red, ajustes: ajustes)
        #expect(try comercios(contexto).isEmpty)

        try Copias.deshacerRestauracion(en: contexto, red: red, ajustes: ajustes)
        #expect(try comercios(contexto) == ["Bar Central"])
    }

    @Test("Con dos transacciones del mismo id en el almacén, deshacer no lanza y devuelve los datos")
    func idsRepetidos() throws {
        let ajustes = try preferencias()
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let repetido = UUID()
        contexto.insert(MovimientoGuardado(Movimiento(id: repetido, fecha: dia, importe: -5, comercio: "Bar Central")))
        contexto.insert(MovimientoGuardado(Movimiento(id: repetido, fecha: dia, importe: -5, comercio: "Bar Central")))
        try contexto.save()
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }

        try Copias.restaurar(copiaVacia(), en: contexto, red: red, ajustes: ajustes)
        #expect(try comercios(contexto).isEmpty)

        // La red lleva ids repetidos y no pasaría `validar`: deshacer no la valida.
        try Copias.deshacerRestauracion(en: contexto, red: red, ajustes: ajustes)
        #expect(try comercios(contexto) == ["Bar Central", "Bar Central"])
    }

    @Test("Restaurar una copia sin bloque de ajustes deja el fondo sin cuenta si la copia no la trae")
    func copiaAntiguaSinLaCuentaDelFondo() throws {
        let ajustes = try preferencias()
        ajustes.set(UUID().uuidString, forKey: FondoGuardado.claveCuenta)
        ajustes.set(6, forKey: FondoGuardado.claveMeses)
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let red = Copias.Red.dePrueba()
        defer { CopiaAutomatica.borrar(red.carpeta) }
        let antigua = copiaVacia()
        #expect(antigua.ajustes == nil)

        try Copias.restaurar(antigua, en: contexto, red: red, ajustes: ajustes)

        #expect(ajustes.object(forKey: FondoGuardado.claveCuenta) == nil)
        // Lo que no apunta a ninguna cuenta se queda.
        #expect(ajustes.integer(forKey: FondoGuardado.claveMeses) == 6)
    }
}
