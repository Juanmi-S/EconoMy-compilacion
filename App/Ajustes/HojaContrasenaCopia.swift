import EconoMyCore
import SwiftUI

/// Pide la contraseña de la copia de seguridad: dos veces al protegerla y una al abrirla.
struct HojaContrasenaCopia: View {
    enum Modo: Identifiable {
        case proteger, abrir
        var id: Self { self }
    }

    let modo: Modo
    /// Cifra o descifra con la contraseña. Devuelve el error que hay que enseñar, o `nil` si fue bien.
    let continuar: @MainActor (String) async -> String?

    @Environment(\.dismiss) private var cerrar
    @State private var contrasena = ""
    @State private var repetida = ""
    @State private var error: String?
    @State private var trabajando = false
    @FocusState private var enfocado: Bool

    private var problema: String? {
        modo == .abrir ? (contrasena.isEmpty ? "" : nil)
            : CopiaProtegida.problema(contrasena: contrasena, repetida: repetida)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Contraseña", text: $contrasena)
                        .textContentType(modo == .proteger ? .newPassword : .password)
                        .focused($enfocado)
                        .submitLabel(modo == .proteger ? .next : .go)
                    if modo == .proteger {
                        SecureField("Repite la contraseña", text: $repetida)
                            .textContentType(.newPassword)
                            .submitLabel(.go)
                    }
                } footer: {
                    if modo == .proteger {
                        Text("Al menos \(CopiaProtegida.longitudMinima) caracteres. Guárdala en un sitio seguro: si la olvidas, nadie puede abrir la copia, tampoco tú.")
                    } else {
                        Text("La que pusiste al hacer la copia.")
                    }
                }

                if let mensaje = error ?? (repetida.isEmpty ? nil : problema), !mensaje.isEmpty {
                    Section {
                        Label(mensaje, systemImage: "exclamationmark.triangle.fill")
                    }
                }
            }
            .onSubmit(confirmar)
            .navigationTitle(modo == .proteger ? "Proteger la copia" : "Copia protegida")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { cerrar() }
                        .disabled(trabajando)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if trabajando {
                        ProgressView()
                            .accessibilityLabel(modo == .proteger ? "Cifrando la copia" : "Abriendo la copia")
                    } else {
                        Button(modo == .proteger ? "Guardar" : "Abrir", action: confirmar)
                            .disabled(problema != nil)
                    }
                }
            }
            .interactiveDismissDisabled(trabajando)
            .onAppear { enfocado = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func confirmar() {
        guard problema == nil, !trabajando else { return }
        trabajando = true
        error = nil
        Task {
            if let fallo = await continuar(contrasena) {
                error = fallo
                trabajando = false
            } else {
                cerrar()
            }
        }
    }
}
