import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Línea base del banco de pruebas de la app: el esquema completo se guarda y se lee.
@MainActor
@Suite("Almacén")
struct AlmacenTests {
    private let hoy = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now

    @Test("Cada modelo del esquema se guarda y se vuelve a leer")
    func guardaYLeeCadaModelo() throws {
        let contenedor = Almacen.crearContenedor(enMemoria: true)
        let escritura = ModelContext(contenedor)
        DatosDemo.cargar(en: escritura, hoy: hoy)
        escritura.insert(AliasEmyGuardado(alias: "el súper", destino: "Supermercado"))
        escritura.insert(MensajeEmyGuardado(id: UUID(), pregunta: "¿Cuánto gasté en octubre?", respuesta: nil))
        escritura.insert(LoteGuardado(LoteDeImportacion(fecha: hoy, cuentaID: nil, archivo: "extracto.csv", creadas: 3)))
        escritura.insert(AjusteRecurrenteGuardado(AjusteRecurrente(recurrente: "netflix", descartado: true)))
        try escritura.save()

        // Otro contexto: lo que se cuenta sale del almacén, no de la memoria del primero.
        let lectura = ModelContext(contenedor)
        #expect(EsquemaV1.models.count == 15)
        for modelo in EsquemaV1.models {
            let guardados = try cuantos(modelo, en: lectura)
            #expect(guardados > 0, "No hay ningún \(modelo) guardado")
        }
        #expect(try cuantos(CuentaGuardada.self, en: lectura) == 5)
    }

    @Test("Una transacción sale del almacén igual que entró")
    func transaccionDeIdaYVuelta() throws {
        let original = Movimiento(
            fecha: hoy, importe: try #require(Decimal(string: "-12.35")), conceptoOriginal: "SUPER LA PLAZA 1234",
            comercio: "Super La Plaza", nota: "Con cupón", origen: .applePay, estado: .porRevisar,
            cuentaID: UUID(), categoriaID: UUID(), origenCategoria: .regla, transferenciaPar: UUID(), aportante: .yo,
            banco: ApunteBancario(
                fecha: hoy.addingTimeInterval(86_400), importe: try #require(Decimal(string: "-12.35")),
                concepto: "COMPRA TARJ. 1234 SUPER LA PLAZA"),
            traspasoDescartado: UUID(), lote: UUID(), traspasoManual: true, tarjeta: "Visa Azul")
        let contenedor = Almacen.crearContenedor(enMemoria: true)
        let escritura = ModelContext(contenedor)
        escritura.insert(MovimientoGuardado(original))
        try escritura.save()

        // El contexto de lectura tiene que seguir vivo mientras se usan sus objetos.
        let lectura = ModelContext(contenedor)
        let leidos = try lectura.fetch(FetchDescriptor<MovimientoGuardado>())
        #expect(leidos.map(\.nucleo) == [original])
    }

    @Test("El medidor de rendimiento da un tiempo por paso y no deja su archivo")
    func medidorDeRendimiento() async {
        let temporales = FileManager.default.temporaryDirectory
        func suyos() -> [String] {
            ((try? FileManager.default.contentsOfDirectory(atPath: temporales.path)) ?? [])
                .filter { $0.hasPrefix("medidor-") }
        }
        let antes = suyos()

        let informe = await MedidorDeRendimiento.medir(cantidad: 300, hoy: hoy)

        // Con 300 transacciones no se importan las 5000 líneas.
        let pasos = MedidorDeRendimiento.Paso.allCases.filter { $0 != .importar5000 }
        #expect(informe.medidas.map(\.nombre) == pasos.map(\.rawValue))
        #expect(informe.medidas.allSatisfy { $0.segundos >= 0 })
        #expect(suyos() == antes)
    }

    private func cuantos<Modelo: PersistentModel>(_ tipo: Modelo.Type, en contexto: ModelContext) throws -> Int {
        try contexto.fetchCount(FetchDescriptor<Modelo>())
    }
}
