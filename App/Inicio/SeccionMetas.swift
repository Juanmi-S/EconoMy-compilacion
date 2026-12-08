import Charts
import EconoMyCore
import SwiftData
import SwiftUI

/// Tarjeta de Inicio: el fondo de emergencia y cómo van las metas.
struct SeccionMetas: View {
    let fondo: FondoDeEmergencia?
    let metas: [ProgresoMeta]

    var body: some View {
        Section("Metas") {
            if let fondo {
                NavigationLink {
                    VistaMetas()
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Fondo de emergencia")
                            Text(fondo.mesesCubiertos.map { "Cubre \(Plural.de(texto: Formato.editable($0), "mes", "meses")) de gasto · objetivo \(fondo.objetivoMeses)" }
                                 ?? Formato.dinero(fondo.saldo))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "checkmark.shield")
                    }
                }
            }
            ForEach(metas.prefix(2)) { progreso in
                NavigationLink {
                    VistaMetas()
                } label: {
                    FilaAdaptable {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(progreso.meta.nombre)
                                Text("\(Formato.dinero(progreso.ahorrado)) de \(Formato.dinero(progreso.meta.objetivo))")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: progreso.meta.icono)
                        }
                    } cifra: {
                        Text(Formato.porcentaje(progreso.fraccion))
                            .monospacedDigit()
                    }
                }
            }
            if fondo == nil && metas.isEmpty {
                NavigationLink {
                    VistaMetas()
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ahorra para algo")
                            Text("Metas y fondo de emergencia")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "target")
                    }
                }
            } else if metas.count > 2 {
                NavigationLink("Ver las \(metas.count) metas") { VistaMetas() }
            }
        }
    }
}
