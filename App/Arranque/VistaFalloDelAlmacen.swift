import SwiftUI
import UIKit

/// Lo que se ve si la base de datos no se puede abrir (por ejemplo, tras una actualización
/// que cambia los datos y falla al adaptarlos). No se pierde nada: el archivo sigue en el
/// iPhone. La pantalla dice el código del error, deja copiarlo y deja sacar el archivo.
struct VistaFalloDelAlmacen: View {
    let fallo: FalloDelAlmacen
    let archivos: [URL]
    /// El archivo de datos tal como estaba antes de la última actualización que lo cambió.
    var copiaAnterior: [URL] = []

    /// El mismo ajuste que usa el bloqueo de la app. Sin tocar la base de datos, que no abre.
    @AppStorage("bloqueoActivado") private var bloqueoActivado = true

    @Environment(\.scenePhase) private var faseDeEscena

    @State private var copiado = false
    /// El dueño se ha identificado: ya se puede sacar el archivo.
    @State private var identificado = false
    @State private var identificandose = false
    @State private var identificacionFallida = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("No se pueden abrir tus datos", systemImage: "externaldrive.badge.xmark")
                            .font(.headline)
                        Text(Self.explicacion)
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Text(fallo.texto)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                    Button(copiado ? "Copiado" : "Copiar el código") {
                        UIPasteboard.general.string = fallo.texto
                        copiado = true
                    }
                } header: {
                    Text("Qué ha pasado")
                } footer: {
                    Text("Este código dice por qué no se han podido abrir. No lleva ningún dato tuyo.")
                }

                Section {
                    if archivos.isEmpty {
                        Text("No se encuentra el archivo de datos.")
                    } else if !ExportacionDelAlmacen.pideIdentificarse(bloqueoActivado: bloqueoActivado) || identificado {
                        ShareLink(items: archivos) {
                            Label("Exportar el archivo de datos", systemImage: "square.and.arrow.up")
                        }
                        if !copiaAnterior.isEmpty {
                            ShareLink(items: copiaAnterior) {
                                Label("Exportar la copia de antes de actualizar", systemImage: "clock.arrow.circlepath")
                            }
                        }
                    } else {
                        Button {
                            identificarse()
                        } label: {
                            Label("Identifícate para exportar los datos", systemImage: "faceid")
                        }
                        .disabled(identificandose)
                        if identificacionFallida {
                            Text("No se ha podido comprobar que eres tú. Vuelve a intentarlo.")
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Guarda una copia del archivo tal como está, por ejemplo en Archivos. Lleva todos tus datos sin cifrar: no lo envíes a nadie.")
                }

                Section("Qué puedes hacer") {
                    Text(Self.queHacer)
                }
            }
            // La identificación no caduca y aquí no actúa el bloqueo de la app: al pasar a segundo
            // plano hay que identificarse otra vez. Solo `.background`: la hoja de exportar o la de
            // Face ID dejan la escena `.inactive` un momento y no deben tirar la identificación.
            .onChange(of: faseDeEscena) { _, nueva in
                if nueva == .background { identificado = false }
            }
            .navigationTitle("EconoMy")
        }
    }

    private func identificarse() {
        identificandose = true
        identificacionFallida = false
        Task {
            let bien = await ExportacionDelAlmacen.identificar(
                bloqueoActivado: bloqueoActivado, con: Autenticacion.actual)
            identificado = bien
            identificacionFallida = !bien
            identificandose = false
        }
    }

    static let explicacion = "Siguen guardados en este iPhone y EconoMy no ha tocado nada. "
        + "No borres la app: perderías lo que no esté en una copia de seguridad."
    static let queHacer = "Cierra EconoMy del todo y vuelve a abrirla. Si sigue igual y acabas de actualizarla, "
        + "espera a la siguiente versión: tus datos seguirán aquí."
}

/// Sacar el archivo de datos sin cifrar pide identificarse si la app tiene el bloqueo puesto:
/// esta pantalla se enseña en lugar de la app, sin pasar por Face ID.
enum ExportacionDelAlmacen {
    static func pideIdentificarse(bloqueoActivado: Bool) -> Bool {
        bloqueoActivado
    }

    /// Si se puede exportar. Sin bloqueo, sí; con bloqueo, solo si el autenticador confirma.
    static func identificar(bloqueoActivado: Bool, con autenticador: any Autenticador) async -> Bool {
        guard pideIdentificarse(bloqueoActivado: bloqueoActivado) else { return true }
        return await autenticador.autenticar(motivo: "Confirma que eres tú para exportar tus datos")
    }
}
