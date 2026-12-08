import EconoMyCore
import SwiftUI

/// Un CSV que la app no reconoce: el usuario dice cuál es cada columna, ve cómo se leería y,
/// si le vale, la app lo recuerda para los próximos archivos con las mismas cabeceras.
struct VistaAsignarColumnas: View {
    let archivo: ArchivoPorAsignar
    let alElegir: (ExtractoLeido) -> Void

    @Environment(\.dismiss) private var cerrar
    @State private var asignacion: AsignacionDeColumnas
    /// El archivo ya como texto: se lee una vez.
    private let texto: String

    init(archivo: ArchivoPorAsignar, alElegir: @escaping (ExtractoLeido) -> Void) {
        self.archivo = archivo
        self.alElegir = alElegir
        texto = ExtractoCSV.texto(de: archivo.datos) ?? ""
        // Lo que se eligió la otra vez o, si es la primera, lo que parece por lo que trae cada columna.
        _asignacion = State(initialValue: archivo.mapa.map { AsignacionDeColumnas($0) } ?? ExtractoCSV.propuesta(para: archivo.tabla))
    }

    /// Cómo se lee el archivo con esas columnas. `nil` si faltan columnas o no sale ninguna fila.
    static func lectura(de texto: String, con asignacion: AsignacionDeColumnas) -> Extracto? {
        guard let mapa = asignacion.mapa else { return nil }
        return try? ExtractoCSV.leer(texto: texto, mapa: mapa)
    }

    /// Lo que falta para poder leerlo, dicho para el usuario.
    static func loQueFalta(_ asignacion: AsignacionDeColumnas) -> String {
        if asignacion.fecha == nil { return "Elige la columna de la fecha." }
        if asignacion.concepto == nil { return "Elige la columna del concepto." }
        let sinImporte = asignacion.repartido
            ? asignacion.cargo == nil && asignacion.abono == nil
            : asignacion.importe == nil
        if sinImporte {
            return asignacion.repartido ? "Elige la columna de los cargos o la de los abonos." : "Elige la columna del importe."
        }
        if asignacion.mapa == nil { return "Una misma columna no puede ser dos cosas." }
        return "Con estas columnas no se lee ninguna fila con fecha e importe."
    }

    var body: some View {
        let leido = Self.lectura(de: texto, con: asignacion)

        NavigationStack {
            Form {
                Section {
                    selector("Fecha", $asignacion.fecha)
                    selector("Concepto", $asignacion.concepto)
                    Picker("El importe va en", selection: $asignacion.repartido) {
                        Text("Una columna").tag(false)
                        Text("Cargos y abonos").tag(true)
                    }
                    if asignacion.repartido {
                        selector("Cargos", $asignacion.cargo)
                        selector("Abonos", $asignacion.abono)
                    } else {
                        selector("Importe", $asignacion.importe)
                    }
                    selector("Saldo", $asignacion.saldo, opcional: true)
                } header: {
                    Text("Qué es cada columna")
                } footer: {
                    Text("Junto a cada columna va un ejemplo de lo que trae el archivo. El saldo es opcional: si lo eliges, la app comprueba que las cuentas cuadran.")
                }

                Section {
                    if let leido {
                        ForEach(Array(leido.lineas.prefix(3).enumerated()), id: \.offset) { _, linea in
                            FilaAdaptable {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(linea.concepto)
                                        .unaLineaSalvoConLetraGrande()
                                    Text(Formato.fechaCorta(linea.fecha))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            } cifra: {
                                Text(Formato.dinero(linea.importe))
                                    .monospacedDigit()
                                    .foregroundStyle(linea.importe > 0 ? Estilo.ingreso : Color.primary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } else {
                        Text(Self.loQueFalta(asignacion))
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Así se leería")
                } footer: {
                    if let leido {
                        Text(Self.resumen(leido))
                    }
                }
            }
            .navigationTitle("Columnas del archivo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { cerrar() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Usar", action: usar)
                        .disabled(leido == nil)
                }
            }
        }
    }

    /// «12 transacciones.» y los avisos del lector, si los hay.
    static func resumen(_ extracto: Extracto) -> String {
        let cuantas = extracto.lineas.count == 1 ? "1 transacción." : "\(extracto.lineas.count) transacciones."
        return ([cuantas] + extracto.avisos).joined(separator: " ")
    }

    private func selector(_ titulo: String, _ columna: Binding<Int?>, opcional: Bool = false) -> some View {
        Picker(titulo, selection: columna) {
            Text(opcional ? "Ninguna" : "Elige una").tag(Int?.none)
            ForEach(0..<archivo.tabla.columnas, id: \.self) { indice in
                Text(archivo.tabla.etiqueta(indice)).tag(Optional(indice))
            }
        }
        .pickerStyle(.menu)
    }

    private func usar() {
        guard let mapa = asignacion.mapa, let leido = try? LectorDeExtractos.leer(archivo, con: mapa) else { return }
        MapasDeColumnas.recordar(mapa, para: archivo.tabla.firma)
        alElegir(leido)
        cerrar()
    }
}
