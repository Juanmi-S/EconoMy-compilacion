import EconoMyCore
import SwiftUI

/// Los filtros de la lista de Transacciones: cuenta, categoría e importe.
struct FiltrosDeMovimientos: Equatable {
    var cuenta: UUID?
    var categoria: UUID?
    var importe: FiltroDeImporte?

    var hayAlguno: Bool { cuenta != nil || categoria != nil || importe != nil }

    /// Si una transacción pasa los filtros. Sin filtro de cuenta se quitan las cuentas
    /// compartidas: tienen su propia pantalla y su dinero ya contó al aportarlo.
    func admite(cuentaID: UUID?, categoriaID: UUID?, importe valor: Decimal, compartidas: Set<UUID>) -> Bool {
        if let cuenta {
            if cuentaID != cuenta { return false }
        } else if let cuentaID, compartidas.contains(cuentaID) {
            return false
        }
        if let categoria, categoriaID != categoria { return false }
        if let importe, !importe.admite(valor) { return false }
        return true
    }

    /// «Supermercado», «Nómina», «Supermercado en Nómina», «entre 10 y 50 €» o
    /// «Supermercado en Nómina, entre 10 y 50 €».
    func descripcion(cuenta: String?, categoria: String?) -> String {
        let deQue: String? = switch (categoria, cuenta) {
        case let (categoria?, cuenta?): "\(categoria) en \(cuenta)"
        case let (categoria?, nil): categoria
        case let (nil, cuenta?): cuenta
        case (nil, nil): nil
        }
        switch (deQue, importe?.texto) {
        case let (deQue?, tramo?): return "\(deQue), \(tramo)"
        case let (deQue?, nil): return deQue
        case let (nil, tramo?): return tramo
        case (nil, nil): return "esa selección"
        }
    }
}

extension FiltroDeImporte {
    /// «entre 10 y 50 €», «desde 10 €», «hasta 50 €», «10 €» si es un importe exacto.
    var texto: String {
        switch (minimo, maximo) {
        case let (minimo?, maximo?) where minimo == maximo: "\(Formato.editable(minimo)) €"
        case let (minimo?, maximo?): "entre \(Formato.editable(minimo)) y \(Formato.editable(maximo)) €"
        case let (minimo?, nil): "desde \(Formato.editable(minimo)) €"
        case let (nil, maximo?): "hasta \(Formato.editable(maximo)) €"
        case (nil, nil): "cualquier importe"
        }
    }

    /// Para el botón del filtro: «10–50 €», «Desde 10 €», «Hasta 50 €».
    var etiqueta: String {
        switch (minimo, maximo) {
        case let (minimo?, maximo?) where minimo == maximo: "\(Formato.editable(minimo)) €"
        case let (minimo?, maximo?): "\(Formato.editable(minimo))–\(Formato.editable(maximo)) €"
        case let (minimo?, nil): "Desde \(Formato.editable(minimo)) €"
        case let (nil, maximo?): "Hasta \(Formato.editable(maximo)) €"
        case (nil, nil): "Cualquier importe"
        }
    }

    /// Lo escrito en «Desde» y «Hasta». `nil` si los dos están vacíos (sin filtro).
    static func escrito(desde: String, hasta: String) -> FiltroDeImporte? {
        FiltroDeImporte(minimo: LectorDeImportes.tecleado(desde), maximo: LectorDeImportes.tecleado(hasta))
    }

    /// Si lo escrito se entiende: cada campo, vacío o una cifra.
    static func seEntiende(desde: String, hasta: String) -> Bool {
        [desde, hasta].allSatisfy { $0.limpio.isEmpty || LectorDeImportes.tecleado($0) != nil }
    }
}

/// La hoja para elegir el tramo de importes.
struct HojaFiltroDeImporte: View {
    @Binding var filtro: FiltroDeImporte?

    @Environment(\.dismiss) private var cerrar
    @State private var desde: String
    @State private var hasta: String

    init(filtro: Binding<FiltroDeImporte?>) {
        _filtro = filtro
        _desde = State(initialValue: filtro.wrappedValue?.minimo.map { Formato.editable($0) } ?? "")
        _hasta = State(initialValue: filtro.wrappedValue?.maximo.map { Formato.editable($0) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CampoCifra(titulo: "Desde", texto: $desde, marcador: "Sin mínimo")
                    CampoCifra(titulo: "Hasta", texto: $hasta, marcador: "Sin máximo")
                } footer: {
                    Text("Cuenta el importe sin signo: salen los gastos y los ingresos de ese tramo. Deja un campo vacío para no poner ese límite.")
                }
                if filtro != nil {
                    Section {
                        Button("Quitar el filtro de importe", role: .destructive) {
                            filtro = nil
                            cerrar()
                        }
                    }
                }
            }
            .listoEnElTeclado()
            .navigationTitle("Filtrar por importe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { cerrar() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aplicar") {
                        filtro = FiltroDeImporte.escrito(desde: desde, hasta: hasta)
                        cerrar()
                    }
                    .disabled(!FiltroDeImporte.seEntiende(desde: desde, hasta: hasta))
                }
            }
        }
        .presentationDetents([.medium])
    }
}
