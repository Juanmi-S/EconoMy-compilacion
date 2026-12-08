import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Paso 6.10: un CSV de formato desconocido se lee con las columnas que el usuario elige a
/// mano, y la app las recuerda para ese formato y para esa cuenta.
@MainActor
@Suite("CSV desconocido en la app")
struct ColumnasAManoAppTests {
    private let raro = """
        Banco Azul;Cuenta 1234;;;
        Cuándo;Qué;Cuánto;Queda;Ref
        05/11/2026;SUPER LA PLAZA;-23,40;976,60;A1
        06/11/2026;GIMNASIO CENTRO;-35,00;941,60;A2
        07/11/2026;NOMINA;1.500,00;2.441,60;A3
        08/11/2026;CAFE;-1,50;2.440,10;A4
        """

    private let delMesSiguiente = """
        Cuándo;Qué;Cuánto;Queda;Ref
        01/12/2026;PANADERIA;-2,10;2.438,00;B1
        02/12/2026;GIMNASIO CENTRO;-35,00;2.403,00;B2
        """

    private func ajustes() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "columnas-\(UUID().uuidString)"))
    }

    /// Lo que pide el lector cuando no reconoce ni recuerda las columnas.
    private func porAsignar(_ texto: String, _ ajustes: UserDefaults) throws -> ArchivoPorAsignar {
        do {
            _ = try LectorDeExtractos.leer(Data(texto.utf8), nombre: "raro.csv", ajustes: ajustes)
        } catch let pendiente as ColumnasPorAsignar {
            return pendiente.archivo
        }
        Issue.record("El lector no ha pedido las columnas")
        throw CancellationError()
    }

    @Test("Un CSV que no se reconoce pide las columnas, con sus cabeceras y una propuesta")
    func pideLasColumnas() throws {
        let archivo = try porAsignar(raro, try ajustes())
        #expect(archivo.nombre == "raro.csv")
        #expect(archivo.tabla.cabeceras == ["Cuándo", "Qué", "Cuánto", "Queda", "Ref"])
        #expect(archivo.mapa == nil)

        let propuesta = ExtractoCSV.propuesta(para: archivo.tabla)
        #expect(propuesta.mapa == MapaDeColumnas(fecha: 0, concepto: 1, importe: 2))
        let leido = try #require(VistaAsignarColumnas.lectura(de: raro, con: propuesta))
        #expect(leido.lineas.count == 4)
        #expect(VistaAsignarColumnas.resumen(leido) == "4 transacciones.")
    }

    @Test("Con las columnas elegidas se lee entero, y el siguiente archivo del mismo formato se lee solo")
    func seRecuerda() throws {
        let ajustes = try ajustes()
        let archivo = try porAsignar(raro, ajustes)
        let mapa = MapaDeColumnas(fecha: 0, concepto: 1, importe: 2, saldo: 3)

        let leido = try LectorDeExtractos.leer(archivo, con: mapa)
        #expect(leido.extracto.lineas.count == 4)
        #expect(leido.extracto.saldoFinal == Decimal(string: "2440.1"))
        #expect(leido.formato == "CSV")
        #expect(leido.porAsignar?.mapa == mapa)

        // Hasta que no se recuerda, el mismo archivo vuelve a pedir las columnas.
        _ = try porAsignar(raro, ajustes)
        MapasDeColumnas.recordar(mapa, para: archivo.tabla.firma, en: ajustes)
        #expect(MapasDeColumnas.mapa(para: archivo.tabla.firma, en: ajustes) == mapa)

        // El archivo del mes siguiente, con las mismas cabeceras y sin las líneas de la cuenta.
        let siguientes = try LectorDeExtractos.leer(Data(delMesSiguiente.utf8), nombre: "diciembre.csv", ajustes: ajustes)
        #expect(siguientes.count == 1)
        #expect(siguientes.first?.extracto.lineas.map(\.concepto) == ["PANADERIA", "GIMNASIO CENTRO"])
        #expect(siguientes.first?.porAsignar?.mapa == mapa)

        // Otro formato no se confunde con este.
        let otro = "Cuando;Texto;Euros raros\n01/12/2026;PAN;-2,10"
        let pendiente = try porAsignar(otro, ajustes)
        #expect(pendiente.mapa == nil)
    }

    @Test("Si las columnas recordadas ya no sirven, se vuelven a pedir con las de antes puestas")
    func recordadasQueNoSirven() throws {
        let ajustes = try ajustes()
        let archivo = try porAsignar(raro, ajustes)
        // La fecha en una columna que no trae fechas: no se lee ninguna fila.
        let malo = MapaDeColumnas(fecha: 1, concepto: 0, importe: 2)
        MapasDeColumnas.recordar(malo, para: archivo.tabla.firma, en: ajustes)

        let otraVez = try porAsignar(raro, ajustes)
        #expect(otraVez.mapa == malo)
    }

    @Test("Lo que falta por elegir se dice con palabras")
    func loQueFalta() {
        #expect(VistaAsignarColumnas.loQueFalta(AsignacionDeColumnas()) == "Elige la columna de la fecha.")
        #expect(VistaAsignarColumnas.loQueFalta(AsignacionDeColumnas(fecha: 0)) == "Elige la columna del concepto.")
        #expect(VistaAsignarColumnas.loQueFalta(AsignacionDeColumnas(fecha: 0, concepto: 1)) == "Elige la columna del importe.")
        #expect(VistaAsignarColumnas.loQueFalta(AsignacionDeColumnas(fecha: 0, concepto: 1, repartido: true))
            == "Elige la columna de los cargos o la de los abonos.")
        #expect(VistaAsignarColumnas.loQueFalta(AsignacionDeColumnas(fecha: 0, concepto: 1, importe: 1))
            == "Una misma columna no puede ser dos cosas.")

        // Completo pero con la fecha donde no hay fechas.
        let sinFilas = AsignacionDeColumnas(fecha: 1, concepto: 0, importe: 2)
        #expect(VistaAsignarColumnas.lectura(de: raro, con: sinFilas) == nil)
        #expect(VistaAsignarColumnas.loQueFalta(sinFilas) == "Con estas columnas no se lee ninguna fila con fecha e importe.")
    }

    @Test("La cuenta se recuerda para ese formato")
    func cuentaDelFormato() throws {
        let inicio = Calendar.madrid.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? .now
        let nomina = Cuenta(nombre: "Nómina", fechaSaldoInicial: inicio)
        let ahorro = Cuenta(nombre: "Ahorro", fechaSaldoInicial: inicio)
        let archivo = try porAsignar(raro, try ajustes())
        let firma = archivo.tabla.firma
        let extracto = Extracto()

        let recordadas = [VistaImportarExtracto.claveDeFormato(firma): ahorro.id.uuidString]
        // El formato manda sobre la última cuenta usada.
        #expect(VistaImportarExtracto.cuentaDeLaApp(
            para: extracto, formato: firma, cuentas: [nomina, ahorro], recordadas: recordadas,
            ultima: nomina.id.uuidString) == ahorro.id)
        // Otro formato, o un archivo reconocido: la última.
        #expect(VistaImportarExtracto.cuentaDeLaApp(
            para: extracto, formato: "otro|formato", cuentas: [nomina, ahorro], recordadas: recordadas,
            ultima: nomina.id.uuidString) == nomina.id)
        #expect(VistaImportarExtracto.cuentaDeLaApp(
            para: extracto, cuentas: [nomina, ahorro], recordadas: recordadas, ultima: nomina.id.uuidString) == nomina.id)
    }
}
