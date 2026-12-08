import EconoMyCore
import Foundation
import Testing
@testable import EconoMy

/// Paso 7.9: textos. Un porcentaje con coma decimal, cada pantalla con el nombre de su fila y
/// las líneas de un extracto contadas en singular y en plural.
@MainActor
@Suite("Textos de la app")
struct TextosTests {
    @Test("Un porcentaje se escribe con coma decimal y sin ceros de más: «99,5»")
    func porcentajeConComa() {
        #expect(FormularioRepartoObjetivo.porcentaje(Decimal(string: "99.5") ?? 0) == "99,5")
        #expect(FormularioRepartoObjetivo.porcentaje(100) == "100")
        #expect(FormularioRepartoObjetivo.porcentaje(Decimal(string: "33.33") ?? 0) == "33,33")
        #expect(FormularioRepartoObjetivo.porcentaje(0) == "0")
    }

    @Test("Cada sección de Estadísticas se titula como su fila")
    func tituloIgualQueLaFila() {
        for seccion in SeccionInforme.allCases {
            #expect(seccion.titulo == seccion.nombre)
        }
        #expect(SeccionInforme.reparto.nombre == "Reparto 50/30/20")
        #expect(SeccionInforme.categorias.nombre == "Gastos por categoría")
    }

    @Test("Las líneas de un extracto, en singular y en plural")
    func lineasDelExtracto() {
        #expect(VistaImportarExtracto.apuntes(1) == "1 línea")
        #expect(VistaImportarExtracto.apuntes(0) == "0 líneas")
        #expect(VistaImportarExtracto.apuntes(240) == "240 líneas")
    }
}
