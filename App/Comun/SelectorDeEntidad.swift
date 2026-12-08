import EconoMyCore
import SwiftUI

/// Fila «Entidad» de un formulario de cuenta: abre la lista de bancos (y brókers).
struct FilaEntidad: View {
    @Binding var entidad: String
    let tipo: TipoCuenta
    /// Entidades de tus otras cuentas: salen las primeras en la lista.
    var usadas: [String] = []

    var body: some View {
        NavigationLink {
            SelectorDeEntidad(seleccion: $entidad, tipo: tipo, usadas: usadas)
        } label: {
            LabeledContent("Entidad", value: entidad.isEmpty ? "Sin elegir" : entidad)
        }
    }
}

/// Todos los bancos de España de la A a la Z, con búsqueda; en una cuenta de inversión,
/// los brókers primero. Si la entidad no está, se puede usar el nombre escrito.
struct SelectorDeEntidad: View {
    @Binding var seleccion: String
    let tipo: TipoCuenta
    var usadas: [String] = []

    @Environment(\.dismiss) private var cerrar
    @State private var busqueda: String

    init(seleccion: Binding<String>, tipo: TipoCuenta, usadas: [String] = [], busqueda: String = "") {
        _seleccion = seleccion
        self.tipo = tipo
        self.usadas = usadas
        _busqueda = State(initialValue: busqueda)
    }

    private var esInversion: Bool { tipo == .inversion }

    /// Las de tus otras cuentas sin repetir y de la A a la Z, y la elegida si no está en la lista.
    private var tuyas: [String] {
        var vistas: [String] = []
        let candidatas = usadas + (Entidades.conocida(seleccion) == nil ? [seleccion] : [])
        for nombre in candidatas.map(\.limpio) where !nombre.isEmpty {
            if !vistas.contains(where: { Entidades.mismaEntidad($0, nombre) }) { vistas.append(nombre) }
        }
        return vistas.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var body: some View {
        List {
            if busqueda.limpio.isEmpty {
                lista
            } else {
                resultados
            }
        }
        .searchable(
            text: $busqueda, placement: .navigationBarDrawer(displayMode: .always),
            prompt: esInversion ? "Buscar bróker o banco" : "Buscar banco")
        .autocorrectionDisabled()
        .listSectionIndexVisibility(.visible)
        .navigationTitle("Entidad")
        .tituloDePantalla()
    }

    @ViewBuilder private var lista: some View {
        Section {
            filaNinguna
        }
        if !tuyas.isEmpty {
            Section("Tus entidades") {
                ForEach(tuyas, id: \.self) { fila($0) }
            }
        }
        if esInversion {
            Section("Brókers") {
                ForEach(Entidades.brokers) { fila($0.nombre) }
            }
        }
        Section("Más habituales") {
            ForEach(Entidades.habituales) { fila($0.nombre) }
        }
        ForEach(Entidades.porLetra) { grupo in
            Section(grupo.letra) {
                ForEach(grupo.entidades) { fila($0.nombre) }
            }
            .sectionIndexLabel(grupo.letra)
        }
    }

    @ViewBuilder private var resultados: some View {
        let escrita = busqueda.limpio
        let encontradas = Entidades.buscar(escrita, incluirBrokers: esInversion)
        if !encontradas.isEmpty {
            Section {
                ForEach(encontradas) { resultado in
                    fila(resultado.entidad.nombre, detalle: resultado.porAlias)
                }
            }
        }
        if Entidades.conocida(escrita) == nil {
            Section {
                Button {
                    elegir(escrita)
                } label: {
                    Label("Usar «\(escrita)»", systemImage: "plus")
                }
            } footer: {
                Text(encontradas.isEmpty
                     ? "No está en la lista de bancos de España. Se guardará con el nombre que has escrito."
                     : "Si no es ninguna de estas, se guardará con el nombre que has escrito.")
            }
        }
    }

    private var filaNinguna: some View {
        Button {
            elegir("")
        } label: {
            HStack {
                Text("Ninguna")
                    .foregroundStyle(.primary)
                Spacer()
                if seleccion.limpio.isEmpty { marca }
            }
            .contentShape(.rect)
        }
        // Sin el estilo plano, el texto del botón sale en el color de acento.
        .buttonStyle(.plain)
        .accessibilityAddTraits(seleccion.limpio.isEmpty ? .isSelected : [])
    }

    private func fila(_ nombre: String, detalle: String? = nil) -> some View {
        let elegida = Entidades.mismaEntidad(nombre, seleccion)
        return Button {
            elegir(nombre)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(nombre)
                        .foregroundStyle(.primary)
                    if let detalle {
                        Text(detalle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if elegida { marca }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(elegida ? .isSelected : [])
    }

    private var marca: some View {
        Image(systemName: "checkmark")
            .fontWeight(.semibold)
            .foregroundStyle(.tint)
            .accessibilityHidden(true)
    }

    private func elegir(_ nombre: String) {
        seleccion = nombre
        cerrar()
    }
}
