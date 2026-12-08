import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 6.7: un pago recurrente se puede descartar («no es recurrente»), corregir y añadir a
/// mano. Lo decidido vale en la lista, en Inicio, en los avisos y para Emy.
@MainActor
@Suite("Pagos recurrentes: descartar, corregir y añadir", .serialized)
struct PagosRecurrentesTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12)) ?? .now

    private func dia(_ mes: Int, _ dia: Int, de año: Int = 2026) -> Date {
        Calendar.madrid.date(from: DateComponents(year: año, month: mes, day: dia, hour: 9)) ?? .now
    }

    private struct Base {
        let contexto: ModelContext
        let cuenta: Cuenta
        let categorias: [Categoria]
    }

    /// Una cuenta con dos cuotas que se cobran el día 20 de cada mes, de junio a noviembre.
    private func base() -> Base {
        let contexto = ModelContext(Almacen.crearContenedor(enMemoria: true))
        let cuenta = Cuenta(nombre: "Banco Azul", entidad: "Banco Azul", saldoInicial: 1000, fechaSaldoInicial: dia(1, 1))
        contexto.insert(CuentaGuardada(cuenta))
        let categorias = Categoria.iniciales()
        for categoria in categorias { contexto.insert(CategoriaGuardada(categoria)) }
        for mes in 6...11 {
            cobrar("Gimnasio Centro", -35, el: dia(mes, 20), en: cuenta, contexto)
            cobrar("Academia Norte", -60, el: dia(mes, 20), en: cuenta, contexto)
        }
        try? contexto.save()
        return Base(contexto: contexto, cuenta: cuenta, categorias: categorias)
    }

    private func cobrar(_ comercio: String, _ importe: Decimal, el fecha: Date, en cuenta: Cuenta, _ contexto: ModelContext) {
        contexto.insert(MovimientoGuardado(Movimiento(
            fecha: fecha, importe: importe, comercio: comercio, cuentaID: cuenta.id, categoriaID: nil)))
    }

    private func recurrentes(_ base: Base, hoy: Date? = nil) -> [Recurrente] {
        DatosDeControl(contexto: base.contexto).recurrentes(hoy: hoy ?? self.hoy)
    }

    private func gimnasio(_ base: Base) throws -> Recurrente {
        try #require(recurrentes(base).first { $0.clave.contains("gimnasio") })
    }

    private func ajustes(_ base: Base) -> [AjusteRecurrente] {
        base.contexto.leer(FetchDescriptor<AjusteRecurrenteGuardado>()).map(\.nucleo)
    }

    /// Lo que deja el formulario si no se toca nada.
    private func campos(de recurrente: Recurrente) -> PagosRecurrentes.Campos {
        PagosRecurrentes.Campos(
            comercio: recurrente.comercio, importe: recurrente.importe, periodicidad: recurrente.periodicidad,
            proximaFecha: recurrente.proximaFecha, categoriaID: recurrente.categoriaID, cuentaID: recurrente.cuentaID)
    }

    @Test("Uno descartado no vuelve a salir: ni en la lista, ni en Inicio, ni en los avisos, ni con el cargo siguiente")
    func descartado() async throws {
        let base = base()
        #expect(recurrentes(base).map(\.comercio).sorted() == ["Academia Norte", "Gimnasio Centro"])

        let delGimnasio = try gimnasio(base)
        #expect(PagosRecurrentes.descartar(delGimnasio, ahora: hoy, en: base.contexto))
        #expect(recurrentes(base).map(\.comercio) == ["Academia Norte"])

        // Los avisos.
        let centro = CentroDePrueba()
        let preferencias = try #require(UserDefaults(suiteName: "recurrentes-\(UUID().uuidString)"))
        await AvisosDeControl.programarPagos(contexto: base.contexto, hoy: hoy, centro: centro, ajustes: preferencias)
        #expect(centro.programados.count == 1)
        #expect(centro.programados.allSatisfy { $0.cuerpo.contains("Academia Norte") })

        // Inicio, el día 15: esta semana solo se cobra la academia.
        let dia15 = dia(12, 15)
        let inicio = CalculosInicio(
            cuentas: [base.cuenta],
            movimientos: base.contexto.leer(FetchDescriptor<MovimientoGuardado>()).map(\.nucleo),
            categorias: base.categorias, cartera: .vacia, presupuestos: [], metas: [],
            ajustes: ajustes(base), cuentaFondo: nil, mesesFondo: 3, hoy: dia15)
        #expect(inicio.proximos.map(\.comercio) == ["Academia Norte"])

        // Emy recibe lo decidido.
        #expect(ServicioEmy.datos(contexto: base.contexto).ajustesRecurrentes.count == 1)

        // Llegan los cargos de diciembre: sigue descartado.
        cobrar("Gimnasio Centro", -35, el: dia(12, 20), en: base.cuenta, base.contexto)
        cobrar("Academia Norte", -60, el: dia(12, 20), en: base.cuenta, base.contexto)
        try base.contexto.save()
        let enEnero = dia(1, 3, de: 2027)
        #expect(recurrentes(base, hoy: enEnero).map(\.comercio) == ["Academia Norte"])
        #expect(DatosDeControl(contexto: base.contexto).detectados(hoy: enEnero).count == 2)
        #expect(ajustes(base).count == 1)
    }

    @Test("Uno descartado se puede recuperar, con lo que se le hubiera corregido")
    func recuperado() throws {
        let base = base()
        let delGimnasio = try gimnasio(base)

        PagosRecurrentes.descartar(delGimnasio, ahora: hoy, en: base.contexto)
        let descarte = try #require(ajustes(base).first)
        #expect(descarte.descartado)
        #expect(PagosRecurrentes.recuperar(descarte.id, en: base.contexto))
        #expect(recurrentes(base).count == 2)
        // Solo lo descartaba: no queda ningún ajuste.
        #expect(ajustes(base).isEmpty)

        // Corregido y luego descartado: al recuperarlo conserva la corrección.
        var cambios = campos(de: delGimnasio)
        cambios.importe = Decimal(-40)
        #expect(PagosRecurrentes.corregir(delGimnasio, con: cambios, ahora: hoy, en: base.contexto))
        let corregido = try gimnasio(base)
        #expect(corregido.importe == Decimal(-40))
        PagosRecurrentes.descartar(corregido, ahora: hoy, en: base.contexto)
        #expect(recurrentes(base).count == 1)
        let unico = try #require(ajustes(base).first)
        #expect(ajustes(base).count == 1)

        #expect(PagosRecurrentes.recuperar(unico.id, en: base.contexto))
        let recuperado = try gimnasio(base)
        #expect(recuperado.importe == Decimal(-40))
        #expect(ajustes(base).count == 1)
    }

    @Test("Corregir guarda solo lo que cambia; el pago sigue siendo el mismo y se puede volver a lo detectado")
    func corregido() throws {
        let base = base()
        let delGimnasio = try gimnasio(base)
        let ocio = base.categorias[3].id

        // Guardar sin tocar nada no apunta nada.
        #expect(PagosRecurrentes.corregir(delGimnasio, con: campos(de: delGimnasio), ahora: hoy, en: base.contexto))
        #expect(ajustes(base).isEmpty)

        var cambios = campos(de: delGimnasio)
        cambios.comercio = "Gimnasio"
        cambios.importe = Decimal(-40)
        cambios.categoriaID = ocio
        #expect(PagosRecurrentes.corregir(delGimnasio, con: cambios, ahora: hoy, en: base.contexto))

        let ajuste = try #require(ajustes(base).first)
        #expect(ajuste.recurrente == delGimnasio.id)
        #expect(ajuste.comercio == "Gimnasio")
        #expect(ajuste.importe == Decimal(-40))
        #expect(ajuste.categoriaID == ocio)
        #expect(ajuste.periodicidad == nil)
        #expect(ajuste.proximaFecha == nil)
        #expect(ajuste.cuentaID == nil)

        let visto = try #require(recurrentes(base).first { $0.id == delGimnasio.id })
        #expect(visto.comercio == "Gimnasio")
        #expect(visto.importe == Decimal(-40))
        #expect(visto.categoriaID == ocio)
        #expect(visto.proximaFecha == delGimnasio.proximaFecha)
        #expect(visto.movimientos == delGimnasio.movimientos)

        // Corregirlo otra vez cambia el mismo ajuste: no se acumulan.
        cambios.importe = Decimal(-42)
        #expect(PagosRecurrentes.corregir(delGimnasio, con: cambios, ahora: hoy, en: base.contexto))
        #expect(ajustes(base).count == 1)
        #expect(ajustes(base).first?.id == ajuste.id)
        #expect(ajustes(base).first?.importe == Decimal(-42))

        // Dejarlo como lo detecta la app quita la corrección.
        #expect(PagosRecurrentes.corregir(delGimnasio, con: campos(de: delGimnasio), ahora: hoy, en: base.contexto))
        #expect(ajustes(base).isEmpty)
        #expect(try gimnasio(base) == delGimnasio)
    }

    @Test("Uno añadido a mano sale en la lista y en los avisos, se puede cambiar y se puede borrar")
    func manual() async throws {
        let base = base()
        let seguro = PagosRecurrentes.Campos(
            comercio: "Seguro del coche", importe: Decimal(-300), periodicidad: .anual, proximaFecha: dia(12, 18),
            categoriaID: nil, cuentaID: base.cuenta.id)
        let id = try #require(PagosRecurrentes.anadir(seguro, ahora: hoy, en: base.contexto))

        let anadido = try #require(recurrentes(base).first { $0.comercio == "Seguro del coche" })
        #expect(anadido.esManual)
        #expect(AjustesRecurrentes.idDelManual(anadido) == id)
        #expect(anadido.importe == Decimal(-300))
        #expect(anadido.periodicidad == .anual)
        #expect(recurrentes(base).count == 3)

        let centro = CentroDePrueba()
        let preferencias = try #require(UserDefaults(suiteName: "recurrentes-\(UUID().uuidString)"))
        await AvisosDeControl.programarPagos(contexto: base.contexto, hoy: hoy, centro: centro, ajustes: preferencias)
        #expect(centro.programados.contains { $0.cuerpo.contains("Seguro del coche") })

        var cambios = seguro
        cambios.importe = Decimal(-320)
        cambios.periodicidad = .semestral
        #expect(PagosRecurrentes.cambiar(manual: id, por: cambios, en: base.contexto))
        let cambiado = try #require(recurrentes(base).first { $0.comercio == "Seguro del coche" })
        #expect(cambiado.id == anadido.id)
        #expect(cambiado.importe == Decimal(-320))
        #expect(cambiado.periodicidad == .semestral)
        #expect(ajustes(base).count == 1)

        // Sin nombre o sin importe no se añade nada.
        var sinNombre = seguro
        sinNombre.comercio = "   "
        #expect(PagosRecurrentes.anadir(sinNombre, ahora: hoy, en: base.contexto) == nil)
        var sinImporte = seguro
        sinImporte.importe = 0
        #expect(PagosRecurrentes.anadir(sinImporte, ahora: hoy, en: base.contexto) == nil)
        #expect(ajustes(base).count == 1)

        // «Descartar» uno añadido a mano lo borra.
        #expect(PagosRecurrentes.descartar(cambiado, ahora: hoy, en: base.contexto))
        #expect(ajustes(base).isEmpty)
        #expect(recurrentes(base).count == 2)
    }

    @Test("Al borrar una categoría o una cuenta, los ajustes dejan de apuntar a ellas")
    func borrados() throws {
        let base = base()
        let delGimnasio = try gimnasio(base)
        let ocio = base.categorias[3].id

        var cambios = campos(de: delGimnasio)
        cambios.categoriaID = ocio
        PagosRecurrentes.corregir(delGimnasio, con: cambios, ahora: hoy, en: base.contexto)
        let seguro = PagosRecurrentes.Campos(
            comercio: "Seguro del coche", importe: Decimal(-300), periodicidad: .anual, proximaFecha: dia(12, 18),
            categoriaID: ocio, cuentaID: base.cuenta.id)
        PagosRecurrentes.anadir(seguro, ahora: hoy, en: base.contexto)
        #expect(ajustes(base).count == 2)
        #expect(Borrados.huerfanos(en: Borrador.datos(base.contexto)).isEmpty)

        #expect(Borrador.borrar(.categoria(ocio, pasarA: nil), en: base.contexto) == nil)
        #expect(ajustes(base).count == 2)
        #expect(ajustes(base).allSatisfy { $0.categoriaID == nil })
        #expect(Borrados.huerfanos(en: Borrador.datos(base.contexto)).isEmpty)

        #expect(Borrador.borrar(.cuenta(base.cuenta.id), en: base.contexto) == nil)
        #expect(ajustes(base).allSatisfy { $0.cuentaID == nil })
        #expect(Borrados.huerfanos(en: Borrador.datos(base.contexto)).isEmpty)
        // El añadido a mano sigue: no dependía de las transacciones de la cuenta.
        #expect(recurrentes(base).map(\.comercio) == ["Seguro del coche"])
    }

    @Test("El formulario solo deja guardar con nombre y con un importe mayor que cero")
    func formulario() {
        func campos(_ comercio: String, _ importe: String, ingreso: Bool = false) -> PagosRecurrentes.Campos? {
            FormularioRecurrente.campos(
                comercio: comercio, textoImporte: importe, esIngreso: ingreso, periodicidad: .mensual,
                proximaFecha: hoy, categoriaID: nil, cuentaID: nil)
        }

        let pago = campos("  Gimnasio Centro ", "35,5")
        #expect(pago?.comercio == "Gimnasio Centro")
        #expect(pago?.importe == Decimal(string: "-35.5"))
        // El signo lo pone el tipo, no lo que se teclee.
        #expect(campos("Gimnasio Centro", "-35,5")?.importe == Decimal(string: "-35.5"))
        #expect(campos("Nómina", "1500", ingreso: true)?.importe == Decimal(1500))

        #expect(campos("", "35") == nil)
        #expect(campos("   ", "35") == nil)
        #expect(campos("Gimnasio Centro", "") == nil)
        #expect(campos("Gimnasio Centro", "0") == nil)
        #expect(campos("Gimnasio Centro", "treinta") == nil)
    }
}
