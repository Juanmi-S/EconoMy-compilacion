import EconoMyCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Exportar y restaurar la copia de seguridad (PRD, SEG-2), con contraseña si se quiere.
struct VistaCopiaDeSeguridad: View {
    @Environment(\.modelContext) private var contexto
    @AppStorage("ultimaCopia") private var ultimaCopia: Double = 0
    @AppStorage("recordatorioCopia") private var recordatorio = true
    @AppStorage("copiaConContrasena") private var conContrasena = true

    @State private var documento: DocumentoCopia?
    @State private var nombreArchivo = ""
    @State private var exportando = false
    @State private var importando = false
    @State private var pidiendoContrasena = false
    /// Cuándo se hizo la última restauración que se puede deshacer.
    @State private var ultimaRestauracion: Date?
    @State private var confirmandoDeshacer = false
    @State private var mensaje: String?
    /// Lo que no está bien en la copia que se va a guardar (ver `Copias.avisoAlExportar`): se dice
    /// al terminar de guardarla, para no abrir una alerta encima del selector de Archivos.
    @State private var avisoDeLaCopia: String?

    private var fechaUltima: Date? {
        ultimaCopia == 0 ? nil : Date(timeIntervalSince1970: ultimaCopia)
    }

    var body: some View {
        List {
            Section {
                LabeledContent("Última copia", value: fechaUltima.map(Formato.fechaCorta) ?? "Nunca")
                Toggle("Proteger con contraseña", isOn: $conContrasena)
                Button("Hacer copia ahora", action: exportar)
            } footer: {
                Text(conContrasena
                     ? "La copia va cifrada: sin la contraseña nadie puede leerla, aunque la guardes en iCloud Drive. \(TextosDePrivacidad.paraQueSirveLaCopia)"
                     : "Sin contraseña, cualquiera que abra el archivo puede leer tus cuentas. Guárdalo en un sitio solo tuyo. \(TextosDePrivacidad.paraQueSirveLaCopia)")
            }

            Section {
                Toggle("Recordármelo cada semana", isOn: $recordatorio)
            }

            Section {
                Button("Restaurar desde un archivo…", role: .destructive) {
                    importando = true
                }
                if ultimaRestauracion != nil {
                    Button("Deshacer la última restauración") {
                        confirmandoDeshacer = true
                    }
                }
            } footer: {
                Text(Self.explicacionDeRestaurar)
            }
        }
        .navigationTitle("Copia de seguridad")
        .tituloDePantalla()
        .fileExporter(
            isPresented: $exportando,
            document: documento,
            contentType: .json,
            defaultFilename: nombreArchivo
        ) { resultado in
            switch resultado {
            case .success:
                if let aviso = avisoDeLaCopia {
                    // Una copia dudosa no cuenta como copia hecha: ni se apunta la fecha ni se
                    // programa el recordatorio, así que Inicio y Ajustes siguen pidiendo una.
                    mensaje = aviso
                } else {
                    ultimaCopia = Date.now.timeIntervalSince1970
                    if recordatorio {
                        Task { await Recordatorios.programarCopia(desde: .now) }
                    }
                    mensaje = "Copia guardada."
                }
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled {
                    mensaje = "No se ha podido guardar la copia: \(error.localizedDescription)"
                }
            }
            documento = nil
            avisoDeLaCopia = nil
        }
        .restauradorDeCopias(eligiendo: $importando)
        .sheet(isPresented: $pidiendoContrasena, onDismiss: trasLaContrasena) {
            HojaContrasenaCopia(modo: .proteger, continuar: proteger)
        }
        .confirmationDialog(
            "¿Deshacer la última restauración?", isPresented: $confirmandoDeshacer, titleVisibility: .visible,
            presenting: ultimaRestauracion
        ) { _ in
            Button("Deshacer la restauración", role: .destructive) { deshacer() }
        } message: { fecha in
            Text(Self.preguntaAlDeshacer(fecha))
        }
        .onAppear {
            CopiaAutomatica.borrarLasAntiguas()
            ultimaRestauracion = Copias.ultimaRestauracion()
        }
        .alert(
            "Copia de seguridad",
            isPresented: Binding(get: { mensaje != nil }, set: { if !$0 { mensaje = nil } })
        ) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(mensaje ?? "")
        }
        .onChange(of: recordatorio) { _, activo in
            Task {
                if activo {
                    // Si iOS no deja avisar, el interruptor no se queda encendido en falso.
                    if !(await Recordatorios.programarCopia(desde: fechaUltima ?? .now)) {
                        recordatorio = false
                        mensaje = Avisos.sinPermiso
                    }
                } else {
                    Recordatorios.cancelarCopia()
                }
            }
        }
    }

    // MARK: Exportar

    private func exportar() {
        if recordatorio {
            Task { _ = await Recordatorios.pedirPermiso() }
        }
        if conContrasena {
            pidiendoContrasena = true
            return
        }
        do {
            let copia = try Copias.crear(contexto: contexto)
            avisoDeLaCopia = Copias.avisoAlExportar(copia)
            documento = DocumentoCopia(datos: try copia.codificar())
            nombreArchivo = Copias.nombreArchivo(.now)
            exportando = true
        } catch {
            Diagnostico.compartido.error(.copiaDeSeguridad, error)
            mensaje = "No se ha podido preparar la copia: \(error.localizedDescription)"
        }
    }

    /// Cifra la copia con la contraseña. El selector de Archivos se abre al cerrarse la hoja.
    private func proteger(_ contrasena: String) async -> String? {
        do {
            let hecha = try Copias.crear(contexto: contexto)
            avisoDeLaCopia = Copias.avisoAlExportar(hecha)
            let copia = try hecha.codificar()
            let protegida = try await Task.detached(priority: .userInitiated) {
                try CifradoDeCopias.proteger(copia, contrasena: contrasena)
            }.value
            documento = DocumentoCopia(datos: protegida)
            nombreArchivo = Copias.nombreArchivo(.now) + "-protegida"
            return nil
        } catch {
            Diagnostico.compartido.error(.copiaDeSeguridad, error)
            return "No se ha podido preparar la copia: \(error.localizedDescription)"
        }
    }

    /// Al cerrarse la hoja de la contraseña: abre el selector de Archivos.
    private func trasLaContrasena() {
        if documento != nil {
            exportando = true
        }
    }

    // MARK: Deshacer la última restauración

    static let explicacionDeRestaurar = "Restaurar sustituye todos tus datos por los de la copia. Justo antes, la app guarda "
        + "cifrados los datos que tenías, para que puedas deshacerlo. Solo conserva los de la última restauración."

    static func preguntaAlDeshacer(_ fecha: Date) -> String {
        "Vuelven los datos de justo antes de la restauración del \(Formato.fechaCorta(fecha)). "
            + "Los de ahora se guardan por si quieres volver a ellos."
    }

    static let deshecho = "Restauración deshecha: vuelves a tener los datos de antes."

    private func deshacer() {
        do {
            try Copias.deshacerRestauracion(en: contexto)
            RestauradorDeCopias.trasSustituirLosDatos(aviso: Self.deshecho)
        } catch {
            Diagnostico.compartido.error(.restaurarCopia, error)
            mensaje = Copias.motivo(error)
        }
        ultimaRestauracion = Copias.ultimaRestauracion()
    }
}
