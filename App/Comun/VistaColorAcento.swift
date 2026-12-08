import EconoMyCore
import SwiftUI

struct VistaColorAcento: View {
    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde

    var body: some View {
        List {
            Section {
                ForEach(ColorAcento.allCases) { opcion in
                    Button {
                        withAnimation { acento = opcion }
                    } label: {
                        HStack(spacing: 14) {
                            Circle()
                                .fill(opcion.color)
                                .frame(width: 28, height: 28)
                            Text(opcion.nombre)
                                .foregroundStyle(.primary)
                            Spacer()
                            if opcion == acento {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(opcion.color)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(opcion == acento ? .isSelected : [])
                }
            } footer: {
                Text("Se aplica a botones, interruptores, la barra de pestañas y las gráficas.")
            }

            Section("Vista previa") {
                Toggle("Interruptor", isOn: .constant(true))
                ProgressView(value: 0.65) {
                    Text("Presupuesto usado")
                }
                Button {} label: {
                    Text("Botón principal")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.principal)
            }
        }
        .navigationTitle("Color de acento")
        .tituloDePantalla()
    }
}
