import EconoMyCore
import Foundation
import SwiftData
import Testing
@testable import EconoMy

/// Paso 4.6: la guardia del esquema. Cuando haya una versión instalada, cambiar un modelo sin
/// añadir una versión al plan de migración hace que la base de datos no abra. Estas pruebas
/// lo paran antes: una foto del esquema, las reglas de CloudKit y la copia antes de migrar.
///
/// Paso 8.4: el esquema queda congelado el 8 de diciembre de 2026, con esta foto. Desde aquí,
/// si la prueba de la foto falla no se arregla cambiando la foto: se añade una versión al plan
/// de migración, con su paso y su prueba, y la foto nueva es la de esa versión.
@MainActor
@Suite("Esquema")
struct EsquemaTests {
    /// El esquema tal como lo ve SwiftData: una línea por propiedad guardada.
    static func foto(_ esquema: Schema) -> Set<String> {
        var lineas: Set<String> = []
        for entidad in esquema.entities {
            for atributo in entidad.attributes {
                var tipo = String(describing: atributo.valueType)
                if tipo.hasPrefix("Optional<"), tipo.hasSuffix(">") { tipo = String(tipo.dropFirst(9).dropLast()) }
                if tipo == "NSDecimal" { tipo = "Decimal" }
                lineas.insert("\(entidad.name).\(atributo.name): \(tipo)\(atributo.isOptional ? "?" : "")")
            }
            for relacion in entidad.relationships {
                lineas.insert("\(entidad.name).\(relacion.name): relación")
            }
        }
        return lineas
    }

    /// La foto de `EsquemaV1`, versión 1.0.0. Sale de los modelos de `App/Datos`.
    static let fotoGuardada: Set<String> = [
        "ActivoGuardado.cuentaID: UUID?",
        "ActivoGuardado.id: UUID",
        "ActivoGuardado.isin: String",
        "ActivoGuardado.nombre: String",
        "ActivoGuardado.ticker: String",
        "ActivoGuardado.tipoRaw: String",
        "AjusteRecurrenteGuardado.categoriaID: UUID?",
        "AjusteRecurrenteGuardado.comercio: String?",
        "AjusteRecurrenteGuardado.creadoEn: Date",
        "AjusteRecurrenteGuardado.cuentaID: UUID?",
        "AjusteRecurrenteGuardado.descartado: Bool",
        "AjusteRecurrenteGuardado.id: UUID",
        "AjusteRecurrenteGuardado.importe: Decimal?",
        "AjusteRecurrenteGuardado.periodicidadRaw: String?",
        "AjusteRecurrenteGuardado.proximaFecha: Date?",
        "AjusteRecurrenteGuardado.recurrente: String",
        "AliasEmyGuardado.alias: String",
        "AliasEmyGuardado.creado: Date",
        "AliasEmyGuardado.destino: String",
        "CategoriaGuardada.color: String",
        "CategoriaGuardada.grupoRaw: String",
        "CategoriaGuardada.icono: String",
        "CategoriaGuardada.id: UUID",
        "CategoriaGuardada.nombre: String",
        "CategoriaGuardada.oculta: Bool",
        "CategoriaGuardada.orden: Int",
        "CategoriaGuardada.padreID: UUID?",
        "CuentaGuardada.archivada: Bool",
        "CuentaGuardada.compartida: Bool",
        "CuentaGuardada.entidad: String",
        "CuentaGuardada.fechaSaldoInicial: Date",
        "CuentaGuardada.iban: String",
        "CuentaGuardada.id: UUID",
        "CuentaGuardada.mapaDeColumnasJSON: Data?",
        "CuentaGuardada.nombre: String",
        "CuentaGuardada.orden: Int",
        "CuentaGuardada.porcentajePropio: Decimal?",
        "CuentaGuardada.saldoInicial: Decimal",
        "CuentaGuardada.tarjetasJSON: Data",
        "CuentaGuardada.tipoRaw: String",
        "LoteGuardado.anterioresJSON: Data",
        "LoteGuardado.archivo: String",
        "LoteGuardado.creadas: Int",
        "LoteGuardado.cuentaID: UUID?",
        "LoteGuardado.fecha: Date",
        "LoteGuardado.id: UUID",
        "MensajeEmyGuardado.fecha: Date",
        "MensajeEmyGuardado.id: UUID",
        "MensajeEmyGuardado.pregunta: String?",
        "MensajeEmyGuardado.respuesta: Data?",
        "MetaGuardada.cuentaID: UUID?",
        "MetaGuardada.fechaLimite: Date?",
        "MetaGuardada.icono: String",
        "MetaGuardada.id: UUID",
        "MetaGuardada.nombre: String",
        "MetaGuardada.objetivo: Decimal",
        "MovimientoGuardado.aportanteRaw: String?",
        "MovimientoGuardado.bancoConcepto: String?",
        "MovimientoGuardado.bancoFecha: Date?",
        "MovimientoGuardado.bancoImporte: Decimal?",
        "MovimientoGuardado.categoriaID: UUID?",
        "MovimientoGuardado.comercio: String",
        "MovimientoGuardado.conceptoOriginal: String",
        "MovimientoGuardado.cuentaID: UUID?",
        "MovimientoGuardado.estadoRaw: String",
        "MovimientoGuardado.fecha: Date",
        "MovimientoGuardado.id: UUID",
        "MovimientoGuardado.importe: Decimal",
        "MovimientoGuardado.loteID: UUID?",
        "MovimientoGuardado.nota: String",
        "MovimientoGuardado.origenCategoriaRaw: String?",
        "MovimientoGuardado.origenRaw: String",
        "MovimientoGuardado.tarjeta: String?",
        "MovimientoGuardado.transferenciaPar: UUID?",
        "MovimientoGuardado.traspasoDescartado: UUID?",
        "MovimientoGuardado.traspasoManual: Bool",
        "OperacionGuardada.activoID: UUID",
        "OperacionGuardada.cantidad: Decimal",
        "OperacionGuardada.estadoRaw: String",
        "OperacionGuardada.fecha: Date",
        "OperacionGuardada.gastos: Decimal",
        "OperacionGuardada.id: UUID",
        "OperacionGuardada.planID: UUID?",
        "OperacionGuardada.precio: Decimal",
        "OperacionGuardada.tipoRaw: String",
        "PlanGuardado.activo: Bool",
        "PlanGuardado.activoID: UUID",
        "PlanGuardado.dia: Int",
        "PlanGuardado.generadoHasta: Date?",
        "PlanGuardado.id: UUID",
        "PlanGuardado.importe: Decimal",
        "PlanGuardado.inicio: Date",
        "PlanGuardado.periodicidadRaw: String",
        "PrecioGuardado.activoID: UUID",
        "PrecioGuardado.fecha: Date",
        "PrecioGuardado.valor: Decimal",
        "PresupuestoGuardado.avisar: Bool",
        "PresupuestoGuardado.categoriaID: UUID",
        "PresupuestoGuardado.id: UUID",
        "PresupuestoGuardado.limite: Decimal",
        "ReglaGuardada.categoriaID: UUID",
        "ReglaGuardada.creadaEn: Date",
        "ReglaGuardada.id: UUID",
        "ReglaGuardada.patron: String",
        "ReglaGuardada.prioridad: Int",
        "ReglaGuardada.tipoRaw: String",
        "TicketGuardado.archivo: Data?",
        "TicketGuardado.comercio: String",
        "TicketGuardado.contenido: Data",
        "TicketGuardado.creadoEn: Date",
        "TicketGuardado.fecha: Date?",
        "TicketGuardado.id: UUID",
        "TicketGuardado.movimientoID: UUID?",
        "TicketGuardado.textoOriginal: String",
        "TicketGuardado.tipoArchivo: String",
        "TicketGuardado.total: Decimal",
    ]

    @Test("El esquema es el de la foto: si cambia un modelo, hay que añadir una versión")
    func fotoDelEsquema() {
        let actual = Self.foto(Schema(versionedSchema: EsquemaV1.self))
        let nuevas = actual.subtracting(Self.fotoGuardada).sorted()
        let perdidas = Self.fotoGuardada.subtracting(actual).sorted()
        let aviso = "El esquema ha cambiado. Si ya hay una versión instalada, añade una versión (EsquemaV2) con una "
            + "etapa en PlanDeMigracion; después, actualiza esta foto."
        #expect(nuevas.isEmpty, "\(aviso) En el esquema y no en la foto: \(nuevas)")
        #expect(perdidas.isEmpty, "\(aviso) En la foto y no en el esquema: \(perdidas)")
    }

    @Test("La foto es de la última versión del plan de migración")
    func versionDelPlan() {
        #expect(Almacen.versionDelEsquema == "1.0.0")
        #expect(PlanDeMigracion.schemas.count == 1)
        #expect(PlanDeMigracion.stages.count == PlanDeMigracion.schemas.count - 1)
        #expect(EsquemaV1.models.count == 15)
    }

    @Test("Reglas de CloudKit: nada único y todo opcional o con valor por defecto")
    func reglasDeCloudKit() {
        var incumplen: [String] = []
        for entidad in Schema(versionedSchema: EsquemaV1.self).entities {
            if !entidad.uniquenessConstraints.isEmpty { incumplen.append("\(entidad.name): tiene una restricción de único") }
            for atributo in entidad.attributes {
                if atributo.isUnique { incumplen.append("\(entidad.name).\(atributo.name): es único") }
                if !atributo.isOptional && atributo.defaultValue == nil {
                    incumplen.append("\(entidad.name).\(atributo.name): ni opcional ni con valor por defecto")
                }
            }
            for relacion in entidad.relationships where !relacion.isOptional {
                incumplen.append("\(entidad.name).\(relacion.name): relación obligatoria")
            }
        }
        #expect(incumplen.isEmpty, "\(incumplen)")
    }

    // MARK: Copia antes de migrar

    private func carpeta() throws -> URL {
        let carpeta = URL.temporaryDirectory.appending(path: "esquema-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        return carpeta
    }

    @Test("Antes de abrir con otra versión del esquema se guarda el archivo tal como está")
    func copiaAntesDeMigrar() throws {
        let carpeta = try carpeta()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let archivo = carpeta.appending(path: "datos.store")
        let copias = carpeta.appending(path: "AntesDeMigrar", directoryHint: .isDirectory)
        let dia = Calendar.madrid.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18)) ?? .now

        // Sin archivo no hay nada que copiar.
        #expect(try Almacen.copiarAntesDeMigrar(archivo: archivo, version: "2.0.0", ultimaAbierta: nil, en: copias).isEmpty)

        do {
            let contexto = ModelContext(try Almacen.abrir(en: archivo))
            contexto.insert(MovimientoGuardado(Movimiento(fecha: dia, importe: -30, comercio: "Super La Plaza")))
            try contexto.save()
        }

        // La misma versión que la última vez: no se copia.
        #expect(try Almacen.copiarAntesDeMigrar(archivo: archivo, version: "1.0.0", ultimaAbierta: "1.0.0", en: copias).isEmpty)
        #expect(Almacen.copiaDeAntesDeMigrar(en: copias).isEmpty)

        // Otra versión: se copia entero, y la copia se abre con sus datos.
        let copiados = try Almacen.copiarAntesDeMigrar(archivo: archivo, version: "2.0.0", ultimaAbierta: "1.0.0", en: copias)
        #expect(copiados.first?.lastPathComponent == "datos.store")
        #expect(Almacen.copiaDeAntesDeMigrar(en: copias).map(\.lastPathComponent).contains("datos.store"))
        let copia = ModelContext(try Almacen.abrir(en: copias.appending(path: "datos.store")))
        #expect(try copia.fetch(FetchDescriptor<MovimientoGuardado>()).map(\.comercio) == ["Super La Plaza"])

        // Solo se guarda una: la siguiente sustituye a la anterior.
        try Data("resto".utf8).write(to: copias.appending(path: "viejo.txt"))
        try Almacen.copiarAntesDeMigrar(archivo: archivo, version: "3.0.0", ultimaAbierta: "2.0.0", en: copias)
        #expect(!Almacen.copiaDeAntesDeMigrar(en: copias).map(\.lastPathComponent).contains("viejo.txt"))
    }
}
