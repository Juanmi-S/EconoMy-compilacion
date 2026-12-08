import EconoMyCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Importa el extracto de una cuenta sin duplicar lo que ya hay (PRD, CAP-4 y CAP-6):
/// eliges el archivo, dices de qué cuenta es y revisas antes de guardar. Si el archivo trae
/// varias cuentas (pasa en la Norma 43), se importan de una en una sin volver a elegirlo.
struct VistaImportarExtracto: View {
    @Environment(\.dismiss) private var cerrar
    @Environment(\.modelContext) private var contexto
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    @Query private var importaciones: [LoteGuardado]
    /// Cuenta de la app de cada cuenta de fichero ya importada, en JSON.
    @AppStorage("cuentasDeExtracto") private var cuentasRecordadas = ""
    @AppStorage("ultimaCuentaExtracto") private var ultimaCuenta = ""

    /// Un extracto por cada cuenta que trae el archivo.
    @State private var leidos: [ExtractoLeido]
    /// Cuál de ellos se está importando.
    @State private var elegido = 0
    /// Los que ya se han importado en esta visita, y cuántas transacciones han creado.
    @State private var importados: Set<Int> = []
    @State private var creadas = 0
    @State private var error: String?
    @State private var eligiendo = false
    /// El archivo se está leyendo (fuera del hilo de la pantalla): no se puede lanzar otra lectura.
    @State private var leyendo = false
    /// Un CSV que la app no reconoce: se abre la hoja para decir cuál es cada columna.
    @State private var porAsignar: ArchivoPorAsignar?
    @State private var cuentaID: UUID?
    @State private var revisando: Bool

    private let alTerminar: (Int) -> Void

    init(
        leido: ExtractoLeido? = nil, cuentaID: UUID? = nil, revisando: Bool = false,
        alTerminar: @escaping (Int) -> Void = { _ in }
    ) {
        _leidos = State(initialValue: leido.map { [$0] } ?? [])
        _cuentaID = State(initialValue: cuentaID)
        _revisando = State(initialValue: revisando)
        self.alTerminar = alTerminar
    }

    private var cuentaElegida: CuentaGuardada? {
        cuentas.first { $0.id == cuentaID }
    }

    private var leido: ExtractoLeido? {
        leidos.indices.contains(elegido) ? leidos[elegido] : nil
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Descarga el extracto en la web de tu banco, en Norma 43 o en CSV, y elígelo aquí.")
                        Text("Se lee dentro del iPhone: el archivo no sale de él.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    if let leido {
                        let textos = VStack(alignment: .leading, spacing: 2) {
                            // El nombre del archivo es una sola palabra larga: parte por donde haga falta.
                            Text(leido.nombreArchivo)
                            Text(leidos.count > 1
                                 ? "\(leido.formato) · \(leidos.count) cuentas"
                                 : "\(leido.formato) · \(Self.apuntes(leido.extracto.lineas.count))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        // Con letra de accesibilidad, solo el texto; la vista es la misma siempre.
                        EtiquetaDeFila(simbolo: "doc.text") { textos }
                    }
                    if let archivo = leido?.porAsignar {
                        Button {
                            porAsignar = archivo
                        } label: {
                            EtiquetaDeFila(simbolo: "tablecells") { Text("Cambiar columnas") }
                        }
                    }
                    if leyendo {
                        ProgressView("Leyendo el archivo…")
                    }
                    Button {
                        elegirArchivo()
                    } label: {
                        EtiquetaDeFila(simbolo: "doc.badge.plus") { Text(leido == nil ? "Elegir archivo" : "Elegir otro archivo") }
                    }
                    .disabled(leyendo)
                } header: {
                    Text("Archivo")
                } footer: {
                    if let error {
                        Text(error)
                            .foregroundStyle(.red)
                    } else if leido?.porAsignar != nil {
                        Text("La app no conoce este formato: se ha leído con las columnas que elegiste. Los próximos archivos con las mismas cabeceras se leerán igual.")
                    }
                }

                if leidos.count > 1 {
                    Section {
                        Picker("Cuenta del archivo", selection: $elegido) {
                            ForEach(leidos.indices, id: \.self) { indice in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(leidos[indice].extracto.cuenta ?? "Cuenta \(indice + 1)")
                                    Text(importados.contains(indice)
                                         ? "Importada"
                                         : Self.apuntes(leidos[indice].extracto.lineas.count))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                .tag(indice)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text("Cuentas del archivo")
                    } footer: {
                        Text("El archivo trae \(leidos.count) cuentas. Se importan de una en una: elige cuál y, debajo, a qué cuenta de la app corresponde.")
                    }
                }

                if leido != nil {
                    Section {
                        Picker("Cuenta", selection: $cuentaID) {
                            ForEach(cuentas.filter { !$0.archivada }) { cuenta in
                                Text(cuenta.nombre).tag(Optional(cuenta.id))
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text(leidos.count > 1 ? "Cuenta de la app" : "Cuenta")
                    } footer: {
                        Text("Elige a qué cuenta de la app corresponde el extracto. La próxima vez se acordará.")
                    }
                }

                if !importaciones.isEmpty {
                    Section {
                        NavigationLink {
                            VistaImportaciones()
                        } label: {
                            EtiquetaDeFila(simbolo: "clock.arrow.circlepath") { Text("Importaciones anteriores") }
                        }
                    } footer: {
                        Text("Si importaste un extracto en la cuenta equivocada, o no era el que querías, ahí puedes deshacerlo.")
                    }
                }
            }
            .navigationTitle("Importar extracto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Con alguna cuenta del archivo ya importada, salir no cancela nada.
                    Button(importados.isEmpty ? "Cancelar" : "Cerrar") {
                        if !importados.isEmpty { alTerminar(creadas) }
                        cerrar()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if leido != nil {
                    Button {
                        revisando = true
                    } label: {
                        Text("Revisar importación")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.principal)
                    .controlSize(.large)
                    .disabled(cuentaElegida == nil || importados.contains(elegido) || leyendo)
                    .padding()
                }
            }
            .navigationDestination(isPresented: $revisando) {
                if let leido, let cuenta = cuentaElegida {
                    VistaRevisarImportacion(leido: leido, cuenta: cuenta) { revisada, cuenta in
                        importar(revisada, en: cuenta)
                    }
                    .id(elegido)
                }
            }
        }
        .onChange(of: elegido) {
            // Otra cuenta del archivo: la de la app es la que se recordó para ella, o ninguna.
            guard let leido else { return }
            cuentaID = cuentaRecordada(para: leido, oLaUltima: leidos.count == 1)
        }
        .fileImporter(isPresented: $eligiendo, allowedContentTypes: [.commaSeparatedText, .plainText, .data]) { resultado in
            guard case .success(let url) = resultado else { return }
            abrir { try await LectorDeExtractos.leer(url) }
        }
        .sheet(item: $porAsignar) { archivo in
            VistaAsignarColumnas(archivo: archivo) { leido in
                usar([leido])
            }
        }
    }

    private func elegirArchivo() {
        #if DEBUG
        // Las pruebas de interfaz no pueden elegir un archivo en el selector de iOS: lo traen
        // en una variable de entorno.
        if ModoArranque.actual == .pruebas, let texto = ProcessInfo.processInfo.environment["EXTRACTO_DE_PRUEBA"] {
            abrir { try LectorDeExtractos.leer(Data(texto.utf8), nombre: "extracto-de-prueba.csv") }
            return
        }
        #endif
        eligiendo = true
    }

    private func abrir(_ leer: @escaping () async throws -> [ExtractoLeido]) {
        guard !leyendo else { return }
        leyendo = true
        Task {
            defer { leyendo = false }
            do {
                usar(try await leer())
            } catch let pendiente as ColumnasPorAsignar {
                // No es un error: falta decir cuál es cada columna.
                leidos = []
                error = nil
                porAsignar = pendiente.archivo
            } catch {
                leidos = []
                Diagnostico.compartido.error(.importarExtracto, error)
                self.error = LectorDeExtractos.mensaje(de: error)
            }
        }
    }

    private func usar(_ nuevos: [ExtractoLeido]) {
        leidos = nuevos
        elegido = 0
        importados = []
        error = nil
        if let primero = nuevos.first {
            // Con una sola cuenta en el archivo vale la última que se usó; con varias, no:
            // la segunda acabaría en la cuenta de la primera.
            cuentaID = nuevos.count == 1
                ? cuentaRecordada(para: primero, oLaUltima: true) ?? cuentaID
                : cuentaRecordada(para: primero, oLaUltima: false)
        }
    }

    private func importar(_ revisada: ImportacionRevisada, en cuenta: CuentaGuardada) {
        do {
            creadas += try Importador.guardar(
                revisada, cuenta: cuenta.id, archivo: leido?.nombreArchivo ?? "", en: contexto)
        } catch {
            ErroresDeGuardado.compartido.alGuardar(
                error, mensaje: "No se ha podido guardar la importación y no se ha añadido nada. Vuelve a intentarlo.")
            // La alerta sale en la pantalla de debajo: hay que cerrar esta para que se vea.
            if !importados.isEmpty { alTerminar(creadas) }
            cerrar()
            return
        }
        if let leido { recordar(cuenta, para: leido) }
        importados.insert(elegido)
        Hapticos.hecho()
        if let siguiente = leidos.indices.first(where: { !importados.contains($0) }) {
            // Quedan cuentas del archivo por importar: se vuelve a la lista con la siguiente elegida.
            revisando = false
            elegido = siguiente
        } else {
            alTerminar(creadas)
            cerrar()
        }
        // Las nuevas sin regla piden categoría a Apple Intelligence, como los pagos de Apple Pay.
        Task {
            await Categorizador.categorizarPendientes(contexto: contexto, ia: IA.actual)
            AvisosDeControl.revisarPresupuestos(contexto: contexto)
            // Un extracto puede traer recibos nuevos: sus avisos no esperan a mañana.
            await AvisosDeControl.programarPagos(contexto: contexto)
        }
    }

    /// El número de un fichero se apunta en la cuenta elegida si esta no tiene ninguno y
    /// ninguna otra lo tiene ya (si lo tuviera otra, el reparto dejaría de saber cuál es).
    static func convieneApuntar(_ numero: String, en cuenta: Cuenta, cuentas: [Cuenta]) -> Bool {
        let reducido = AsignadorDeCuenta.numeroReducido(numero)
        guard !reducido.isEmpty, cuenta.iban.limpio.isEmpty else { return false }
        return !cuentas.contains { $0.id != cuenta.id && AsignadorDeCuenta.numeroReducido($0.iban) == reducido }
    }

    static func apuntes(_ cuantos: Int) -> String {
        Plural.de(cuantos, "línea", "líneas")
    }

    // MARK: Cuenta recordada

    private var recordadas: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: Data(cuentasRecordadas.utf8))) ?? [:]
    }

    private func cuentaRecordada(para leido: ExtractoLeido, oLaUltima: Bool) -> UUID? {
        Self.cuentaDeLaApp(
            para: leido.extracto, formato: leido.porAsignar?.tabla.firma, cuentas: cuentas.map(\.nucleo),
            recordadas: recordadas, ultima: oLaUltima ? ultimaCuenta : "")
    }

    /// Con qué clave se recuerda la cuenta de un CSV de columnas elegidas a mano: su formato.
    static func claveDeFormato(_ firma: String) -> String { "csv|" + firma }

    /// A qué cuenta de la app corresponde la cuenta de un fichero: la que tiene apuntado su
    /// número (el IBAN, en la ficha de la cuenta); si ninguna, la que se eligió la otra vez
    /// para ese número o, en un CSV de columnas elegidas a mano, para ese formato; y si
    /// tampoco, la última que se usó (`ultima`, vacía si no vale).
    static func cuentaDeLaApp(
        para extracto: Extracto, formato: String? = nil, cuentas: [Cuenta], recordadas: [String: String], ultima: String
    ) -> UUID? {
        if let suya = AsignadorDeCuenta.cuenta(paraNumero: extracto.cuenta, en: cuentas) { return suya.id }
        let texto = extracto.cuenta.flatMap { recordadas[$0] }
            ?? formato.flatMap { recordadas[claveDeFormato($0)] }
            ?? ultima
        guard let id = UUID(uuidString: texto), cuentas.contains(where: { $0.id == id && !$0.archivada }) else { return nil }
        return id
    }

    private func recordar(_ cuenta: CuentaGuardada, para leido: ExtractoLeido) {
        ultimaCuenta = cuenta.id.uuidString
        var mapa = recordadas
        if let clave = leido.extracto.cuenta, !clave.isEmpty {
            // El número del fichero queda apuntado en la cuenta (si no tenía ninguno): se ve en su
            // ficha, viaja en la copia de seguridad y la próxima vez el extracto va solo a ella.
            if Self.convieneApuntar(clave, en: cuenta.nucleo, cuentas: cuentas.map(\.nucleo)) {
                cuenta.iban = clave
                contexto.guardar()
            }
            mapa[clave] = cuenta.id.uuidString
        } else if let firma = leido.porAsignar?.tabla.firma {
            // Un CSV de columnas elegidas a mano no trae número de cuenta: se recuerda la
            // cuenta de ese formato.
            mapa[Self.claveDeFormato(firma)] = cuenta.id.uuidString
        } else {
            return
        }
        if let datos = try? JSONEncoder().encode(mapa) {
            cuentasRecordadas = String(decoding: datos, as: UTF8.self)
        }
    }
}
