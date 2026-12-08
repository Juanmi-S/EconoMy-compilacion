import SwiftUI

/// Ajustes → Apple Intelligence: si este iPhone la tiene, qué hace en EconoMy y qué hace la
/// app en su lugar cuando no está.
struct VistaAppleIntelligence: View {
    var estado = EstadoDeIA.actual

    var body: some View {
        List {
            SeccionesDeAppleIntelligence(estado: estado)
        }
        .navigationTitle("Apple Intelligence")
        .tituloDePantalla()
    }
}

/// El estado y lo que cambia con ella y sin ella. Aparte, porque la configuración inicial
/// enseña lo mismo en uno de sus pasos.
struct SeccionesDeAppleIntelligence: View {
    let estado: EstadoDeIA

    var body: some View {
        Section {
            Label {
                Text(estado.nombre)
                    .font(.headline)
            } icon: {
                Image(systemName: estado.icono)
                    .foregroundStyle(estado == .disponible ? Estilo.ingreso : Color.secondary)
            }
        } footer: {
            Text(estado.explicacion)
        }

        Section("Con Apple Intelligence") {
            ForEach(TextosDeIA.conElla, id: \.self) { texto in
                Label(texto, systemImage: "sparkles")
            }
        }

        Section {
            ForEach(TextosDeIA.sinElla, id: \.self) { texto in
                Label(texto, systemImage: "checkmark")
            }
        } header: {
            Text("Sin ella")
        } footer: {
            Text("Las cifras las calcula siempre la app: Apple Intelligence solo interpreta lo que escribes.")
        }
    }
}
