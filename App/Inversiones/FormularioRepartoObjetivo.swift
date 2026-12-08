import EconoMyCore
import SwiftData
import SwiftUI

/// Lo que hay escrito en el formulario del reparto objetivo, para saber si ha cambiado.
private struct ContenidoDeReparto: Equatable {
    var porcentajes: [TipoActivo: String]
}

/// El reparto que se quiere por tipo de activo, en porcentaje.
struct FormularioRepartoObjetivo: View {
    @Environment(\.dismiss) private var cerrar
    @AppStorage(RepartoObjetivo.clave) private var guardado = ""
    @State private var textos: [TipoActivo: String] = [:]
    /// Cómo estaba el formulario al abrirse, para saber si hay algo que perder al cerrarlo.
    @State private var inicial: ContenidoDeReparto?
    @State private var descartando = false
    /// El ancho del campo del porcentaje crece con la letra: con un tamaño de accesibilidad no se corta.
    @ScaledMetric(relativeTo: .body) private var anchoDelCampo: CGFloat = 80

    /// Lo escrito en cada tipo; uno vacío es lo mismo que uno sin tocar.
    private var contenido: ContenidoDeReparto {
        ContenidoDeReparto(porcentajes: textos.mapValues(\.limpio).filter { !$0.value.isEmpty })
    }

    /// `true` si se ha tocado algo desde que se abrió.
    private var hayCambios: Bool {
        DescarteDeCambios.hayCambios(inicial: inicial, actual: contenido)
    }

    private var suma: Decimal {
        textos.values.reduce(Decimal(0)) { $0 + (LectorDeImportes.tecleado($1) ?? 0) }
    }

    /// `true` si algún campo se lee como menor que cero: un porcentaje negativo no vale (con
    /// «150» y «-50» la suma da 100 y se guardaría una fracción de 1,5).
    private var hayNegativos: Bool {
        textos.values.contains { (LectorDeImportes.tecleado($0) ?? 0) < 0 }
    }

    /// «99,5», con coma decimal y sin ceros de más.
    static func porcentaje(_ valor: Decimal) -> String {
        valor.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Formato.es))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(TipoActivo.allCases, id: \.self) { tipo in
                        LabeledContent(tipo.nombre) {
                            TextField("0", text: Binding(
                                get: { textos[tipo] ?? "" },
                                set: { textos[tipo] = $0 }))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: anchoDelCampo)
                                .accessibilityLabel("\(tipo.nombre), en porcentaje")
                            Text("%")
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                    }
                } footer: {
                    if hayNegativos {
                        Text("Los porcentajes no pueden ser negativos.")
                    } else {
                        Text(suma == 100 ? "Suma 100 %." : "Suma \(Self.porcentaje(suma)) %: debería ser 100 %.")
                    }
                }
            }
            .listoEnElTeclado()
            .navigationTitle("Reparto objetivo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        DescarteDeCambios.cancelar(hayCambios: hayCambios, preguntando: $descartando, cerrar: { cerrar() })
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        var reparto: [TipoActivo: Decimal] = [:]
                        for (tipo, texto) in textos {
                            if let valor = LectorDeImportes.tecleado(texto), valor > 0 { reparto[tipo] = valor / 100 }
                        }
                        guardado = RepartoObjetivo.escribir(reparto)
                        cerrar()
                    }
                    .disabled(hayNegativos || (suma != 100 && suma != 0))
                }
            }
            .onAppear {
                for (tipo, valor) in RepartoObjetivo.leer(guardado) {
                    textos[tipo] = Formato.editable(valor * 100)
                }
                // Con lo guardado ya puesto en los campos: lo de partida se apunta una sola vez.
                if inicial == nil { inicial = contenido }
            }
            .descarteDeCambios(hayCambios: hayCambios, esNuevo: false, preguntando: $descartando) { cerrar() }
        }
    }
}
