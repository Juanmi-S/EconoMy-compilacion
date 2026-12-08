import EconoMyCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// «Revisar importación»: lo nuevo, lo que ya estaba, lo dudoso, lo repetido y los posibles
/// traspasos entre tus cuentas, antes de guardar nada.
struct VistaRevisarImportacion: View {
    let leido: ExtractoLeido
    let cuenta: CuentaGuardada
    let importar: (ImportacionRevisada, CuentaGuardada) -> Void

    @Query private var movimientos: [MovimientoGuardado]
    @Query private var reglas: [ReglaGuardada]
    @Query private var categorias: [CategoriaGuardada]
    @Query(sort: \CuentaGuardada.orden) private var cuentas: [CuentaGuardada]
    /// Se calcula una sola vez al entrar: las transacciones nuevas nacen aquí con su
    /// identificador, y lo que se responde a las posibles repetidas se guarda por él.
    @State private var conciliacion: Conciliacion?
    /// Posibles repetidas que el usuario reconoce como un pago que ya tenía.
    @State private var mismas: Set<UUID> = []
    /// Lo que había guardado al entrar, para buscar traspasos sin releerlo en cada cambio.
    @State private var existentes: [Movimiento] = []
    /// La huella de `existentes`, calculada una vez al entrar: así no se recorre entera a cada
    /// cambio de interruptor para saber si los traspasos siguen valiendo.
    @State private var firmaDeExistentes = 0
    /// Los traspasos encontrados, que solo se buscan de nuevo si cambian las transacciones que
    /// se van a crear (al reconocer una posible repetida) o las cuentas.
    @State private var memoriaDeTraspasos = Memoria<TraspasosEncontrados>()
    /// Traspasos que la app solo propone y el usuario confirma.
    @State private var traspasosConfirmados: Set<ParDeTransferencia> = []
    /// Se pone al primer toque en «Importar» y no se quita: guardar es síncrono, y un segundo toque
    /// que llegara antes de que la pantalla se cierre repetiría la importación.
    @State private var importando = false

    var body: some View {
        Group {
            if let conciliacion {
                lista(conciliacion)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Revisar importación")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard conciliacion == nil else { return }
            let guardados = movimientos.map(\.nucleo)
            existentes = guardados
            firmaDeExistentes = Firma.de(guardados)
            conciliacion = Conciliador.conciliar(
                leido.extracto.lineas, cuentaID: cuenta.id,
                existentes: guardados, reglas: reglas.map(\.nucleo))
        }
    }

    private func lista(_ conciliacion: Conciliacion) -> some View {
        let (revisada, traspasos) = Self.loQueSeGuarda(
            conciliacion, mismas: mismas, traspasosConfirmados: traspasosConfirmados,
            existentes: existentes, cuentas: cuentas.map(\.nucleo),
            memoria: memoriaDeTraspasos, firmaDeExistentes: firmaDeExistentes)
        let nuevas = revisada.crear.count
        let yaEstaban = revisada.respaldar.count

        return List {
            ResumenImportacion(
                extracto: leido.extracto, cuenta: cuenta, nuevas: nuevas, yaEstaban: yaEstaban,
                repetidas: conciliacion.repetidas, cuentaDudosa: cuentaDudosa(conciliacion))
            SeccionPosiblesRepetidas(dudosas: conciliacion.dudosas, movimientos: movimientos, mismas: $mismas)
            SeccionTraspasos(
                traspasos: traspasos, movimientos: existentes + revisada.crear, cuentas: cuentas,
                confirmados: $traspasosConfirmados)
            SeccionNuevas(nuevos: conciliacion.nuevos, categorias: categorias)
            SeccionYaEstaban(emparejados: conciliacion.emparejados, movimientos: movimientos)
            if conciliacion.repetidas > 0 {
                Section {
                    Label(
                        conciliacion.repetidas == 1
                            ? "1 línea ya se importó antes: no se duplica."
                            : "\(conciliacion.repetidas) líneas ya se importaron antes: no se duplican.",
                        systemImage: "arrow.triangle.2.circlepath")
                } header: {
                    Text("Repetidas (\(conciliacion.repetidas))")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                guard !importando else { return }
                importando = true
                importar(revisada, cuenta)
            } label: {
                Text(Self.textoDelBoton(nuevas: nuevas, yaEstaban: yaEstaban))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.principal)
            .controlSize(.large)
            // Aunque no haya nada nuevo, hay que guardar qué línea respalda a cada pago que ya estaba.
            .disabled(!Self.sePuedeImportar(nuevas: nuevas, yaEstaban: yaEstaban, importando: importando))
            .padding(.horizontal)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            // Con fondo, la lista termina encima del botón y nada se lee por debajo.
            .background(.bar)
        }
    }

    /// Lo que se guarda con lo que el usuario ha respondido, y los traspasos que se le enseñan.
    /// Los traspasos se buscan sobre lo que de verdad se va a crear: una posible repetida que
    /// se reconoce como un pago que ya estaba no puede ser además un lado de un traspaso.
    ///
    /// Buscar traspasos es lo caro (se compara con todo lo guardado) y depende de las
    /// transacciones que se van a crear (`revisada.crear`), de las que ya había (`existentes`,
    /// que no cambian mientras la pantalla está abierta: `firmaDeExistentes` es su huella) y de
    /// las cuentas. Confirmar un traspaso no lo cambia, así que con `memoria` no se repite.
    static func loQueSeGuarda(
        _ conciliacion: Conciliacion, mismas: Set<UUID>, traspasosConfirmados: Set<ParDeTransferencia>,
        existentes: [Movimiento], cuentas: [Cuenta],
        memoria: Memoria<TraspasosEncontrados>? = nil, firmaDeExistentes: Int? = nil
    ) -> (revisada: ImportacionRevisada, traspasos: TraspasosEncontrados) {
        var revisada = conciliacion.revisada(mismas: mismas)
        let nuevos: [Movimiento] = revisada.crear
        let buscar = {
            Transferencias.alImportar(nuevos: nuevos, existentes: existentes, cuentas: cuentas)
        }
        let traspasos: TraspasosEncontrados
        if let memoria {
            let firma = Firma.de(firmaDeExistentes ?? Firma.de(existentes), nuevos, cuentas)
            traspasos = memoria.valor(firma: firma, calcular: buscar)
        } else {
            traspasos = buscar()
        }
        revisada.traspasos = traspasos.sugeridos.filter { traspasosConfirmados.contains($0) }
        return (revisada, traspasos)
    }

    /// El botón admite un toque solo si hay algo que guardar y no se ha tocado ya.
    static func sePuedeImportar(nuevas: Int, yaEstaban: Int, importando: Bool) -> Bool {
        !importando && (nuevas > 0 || yaEstaban > 0)
    }

    static func textoDelBoton(nuevas: Int, yaEstaban: Int) -> String {
        if nuevas == 1 { return "Importar 1 transacción" }
        if nuevas > 1 { return "Importar \(nuevas) transacciones" }
        return yaEstaban > 0 ? "Guardar sin importar nada nuevo" : "No hay nada nuevo que importar"
    }

    /// Ninguna línea coincide con lo que ya hay en la cuenta en esas fechas: quizá no es esa.
    private func cuentaDudosa(_ conciliacion: Conciliacion) -> Bool {
        guard conciliacion.emparejados.isEmpty, conciliacion.dudosas.isEmpty, conciliacion.repetidas == 0 else {
            return false
        }
        let extracto = leido.extracto
        let enLasFechas = movimientos.filter { movimiento in
            guard movimiento.cuentaID == cuenta.id else { return false }
            if let desde = extracto.desde, movimiento.fecha < desde.addingTimeInterval(-86_400) { return false }
            if let hasta = extracto.hasta, movimiento.fecha > hasta.addingTimeInterval(86_400) { return false }
            return true
        }
        return enLasFechas.count >= 3
    }
}

/// Líneas que coinciden en importe y fechas con un pago que ya estaba, pero no en el nombre.
/// No se deciden solas: cada una lleva su interruptor, y sin tocarlo se importa como nueva.
private struct SeccionPosiblesRepetidas: View {
    let dudosas: [PosibleRepetida]
    let movimientos: [MovimientoGuardado]
    @Binding var mismas: Set<UUID>

    var body: some View {
        if !dudosas.isEmpty {
            let porID = Dictionary(movimientos.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
            Section {
                ForEach(dudosas) { dudosa in
                    Toggle(isOn: marcada(dudosa.id)) {
                        VStack(alignment: .leading, spacing: 2) {
                            FilaAdaptable {
                                Text(dudosa.nuevo.comercio)
                                    .unaLineaSalvoConLetraGrande()
                            } cifra: {
                                Text(Formato.dinero(dudosa.linea.importe))
                                    .monospacedDigit()
                                    .foregroundStyle(dudosa.linea.importe > 0 ? Estilo.ingreso : Color.primary)
                            }
                            Text("\(Formato.diaYMes(dudosa.linea.fecha)) · \(dudosa.linea.concepto)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .unaLineaSalvoConLetraGrande()
                            Text(pregunta(porID[dudosa.movimientoID]))
                                .font(.subheadline)
                        }
                    }
                }
            } header: {
                Text("Posibles repetidas (\(dudosas.count))")
            } footer: {
                Text("Coinciden en importe y fecha con un pago que ya tenías, pero el nombre no se parece. Activa las que sean el mismo pago; las demás se importan como nuevas.")
            }
        }
    }

    private func marcada(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { mismas.contains(id) },
            set: { esLaMisma in
                if esLaMisma { mismas.insert(id) } else { mismas.remove(id) }
            })
    }

    private func pregunta(_ pago: MovimientoGuardado?) -> String {
        guard let pago else { return "Es un pago que ya tenía" }
        return "Es el mismo pago que «\(pago.titulo)», del \(Formato.diaYMes(pago.fecha))"
    }
}

/// Una salida y una entrada del mismo importe en dos cuentas tuyas, con pocos días entre ellas.
/// Si el concepto dice que es un traspaso se enlazan solas; si no, cada una lleva su
/// interruptor, y sin tocarlo se importan como un gasto y un ingreso.
private struct SeccionTraspasos: View {
    let traspasos: TraspasosEncontrados
    let movimientos: [Movimiento]
    let cuentas: [CuentaGuardada]
    @Binding var confirmados: Set<ParDeTransferencia>

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    /// Dos líneas con la letra normal; con letra de accesibilidad, las que hagan falta.
    private var dosLineasSalvoLetraGrande: Int? { tamanoLetra.isAccessibilitySize ? nil : 2 }

    var body: some View {
        if !traspasos.seguros.isEmpty || !traspasos.sugeridos.isEmpty {
            let ids = Set((traspasos.seguros + traspasos.sugeridos).flatMap { [$0.salida, $0.entrada] })
            let porID = Dictionary(
                movimientos.filter { ids.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
            let nombres = Dictionary(cuentas.map { ($0.id, $0.nombre) }, uniquingKeysWith: { primero, _ in primero })
            Section {
                if !traspasos.seguros.isEmpty {
                    Label(Self.textoDeLosSeguros(traspasos.seguros.count), systemImage: "arrow.left.arrow.right")
                }
                ForEach(traspasos.sugeridos, id: \.self) { par in
                    Toggle(isOn: marcado(par)) {
                        VStack(alignment: .leading, spacing: 2) {
                            FilaAdaptable {
                                Text("¿Es un traspaso?")
                            } cifra: {
                                Text(Formato.dinero(abs(porID[par.salida]?.importe ?? porID[par.entrada]?.importe ?? 0)))
                                    .monospacedDigit()
                            }
                            Text(Self.lado("Sale de", porID[par.salida], nombres: nombres))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(dosLineasSalvoLetraGrande)
                            Text(Self.lado("Entra en", porID[par.entrada], nombres: nombres))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(dosLineasSalvoLetraGrande)
                        }
                    }
                }
            } header: {
                Text("Traspasos entre tus cuentas (\(traspasos.seguros.count + traspasos.sugeridos.count))")
            } footer: {
                if !traspasos.sugeridos.isEmpty {
                    Text("Coinciden el importe y las fechas en dos cuentas tuyas, pero ningún concepto dice que sea un traspaso. Activa los que lo sean: dejarán de contar como gasto y como ingreso. Los demás se importan como un gasto y un ingreso.")
                }
            }
        }
    }

    private func marcado(_ par: ParDeTransferencia) -> Binding<Bool> {
        Binding(
            get: { confirmados.contains(par) },
            set: { esTraspaso in
                if esTraspaso { confirmados.insert(par) } else { confirmados.remove(par) }
            })
    }

    static func textoDeLosSeguros(_ cuantos: Int) -> String {
        let principio = cuantos == 1
            ? "1 traspaso entre tus cuentas se enlaza solo: no cuenta"
            : "\(cuantos) traspasos entre tus cuentas se enlazan solos: no cuentan"
        return principio + " como gasto ni como ingreso. Si alguno no lo es, ábrelo después y toca «No es un traspaso»."
    }

    /// «Sale de Banco Azul el 10 nov · ORDEN DE PAGO».
    static func lado(_ verbo: String, _ movimiento: Movimiento?, nombres: [UUID: String]) -> String {
        guard let movimiento else { return verbo + " otra cuenta" }
        let cuenta = movimiento.cuentaID.flatMap { nombres[$0] } ?? "otra cuenta"
        let titulo = movimiento.comercio.isEmpty ? movimiento.conceptoOriginal : movimiento.comercio
        let detalle = titulo.isEmpty ? "" : " · " + titulo
        return "\(verbo) \(cuenta) el \(Formato.diaYMes(movimiento.fecha))\(detalle)"
    }
}

private struct ResumenImportacion: View {
    let extracto: Extracto
    let cuenta: CuentaGuardada
    let nuevas: Int
    let yaEstaban: Int
    let repetidas: Int
    let cuentaDudosa: Bool

    @Environment(\.dynamicTypeSize) private var tamanoLetra

    var body: some View {
        Section {
            let disposicion = tamanoLetra.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .top))
            disposicion {
                CifraImportacion(titulo: "Nuevas", valor: nuevas)
                CifraImportacion(titulo: "Ya estaban", valor: yaEstaban)
                CifraImportacion(titulo: "Repetidas", valor: repetidas)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)

            if cuentaDudosa {
                EtiquetaDeFila(simbolo: "exclamationmark.triangle") {
                    Text("Ninguna línea coincide con lo que ya hay en \(cuenta.nombre). Revisa que sea la cuenta correcta.")
                }
            }
            ForEach(extracto.avisos, id: \.self) { aviso in
                EtiquetaDeFila(simbolo: "exclamationmark.triangle") { Text(aviso) }
            }
            if extracto.avisos.isEmpty && extracto.saldoFinal != nil {
                EtiquetaDeFila(simbolo: "checkmark.circle") { Text("Los totales y el saldo final cuadran con los del banco.") }
            }
        } header: {
            Text(cabecera)
        }
    }

    private var cabecera: String {
        guard let desde = extracto.desde, let hasta = extracto.hasta else { return cuenta.nombre }
        return "\(cuenta.nombre) · \(Formato.fechaCorta(desde)) – \(Formato.fechaCorta(hasta))"
    }
}

private struct CifraImportacion: View {
    let titulo: String
    let valor: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titulo)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(valor, format: .number)
                .font(.title2)
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SeccionNuevas: View {
    let nuevos: [Movimiento]
    let categorias: [CategoriaGuardada]

    var body: some View {
        if !nuevos.isEmpty {
            let porID = Dictionary(categorias.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
            Section {
                ForEach(nuevos) { nuevo in
                    let categoria = nuevo.categoriaID.flatMap { porID[$0] }
                    FilaAdaptable {
                        HStack(spacing: 12) {
                            IconoCategoria(icono: categoria?.icono ?? "questionmark", color: categoria?.color ?? "#8E8E93", tamano: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(nuevo.comercio)
                                    .unaLineaSalvoConLetraGrande()
                                Text("\(Formato.diaYMes(nuevo.fecha)) · \(nuevo.conceptoOriginal)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .unaLineaSalvoConLetraGrande()
                            }
                        }
                    } cifra: {
                        Text(Formato.dinero(nuevo.importe))
                            .monospacedDigit()
                            .foregroundStyle(nuevo.importe > 0 ? Estilo.ingreso : Color.primary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Nuevas (\(nuevos.count))")
            } footer: {
                Text("Se guardarán en Por revisar, con la categoría que pongan tus reglas o Apple Intelligence.")
            }
        }
    }
}

private struct SeccionYaEstaban: View {
    let emparejados: [Emparejamiento]
    let movimientos: [MovimientoGuardado]
    @State private var todas = false

    var body: some View {
        if !emparejados.isEmpty {
            let porID = Dictionary(movimientos.map { ($0.id, $0) }, uniquingKeysWith: { primero, _ in primero })
            let visibles = todas ? emparejados : Array(emparejados.prefix(3))
            Section {
                ForEach(Array(visibles.enumerated()), id: \.offset) { _, par in
                    let movimiento = porID[par.movimientoID]
                    FilaAdaptable {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(movimiento?.titulo ?? par.linea.concepto)
                                .unaLineaSalvoConLetraGrande()
                            Text(detalle(movimiento, par))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .unaLineaSalvoConLetraGrande()
                        }
                    } cifra: {
                        Text(Formato.dinero(par.linea.importe))
                            .monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
                if emparejados.count > 3 {
                    Button(todas ? "Ver menos" : "Ver las \(emparejados.count)") {
                        withAnimation { todas.toggle() }
                    }
                }
            } header: {
                Text("Ya estaban (\(emparejados.count))")
            } footer: {
                Text("No se crean otra vez: entraron por Apple Pay, las apuntaste a mano o son transferencias entre tus cuentas.")
            }
        }
    }

    private func detalle(_ movimiento: MovimientoGuardado?, _ par: Emparejamiento) -> String {
        guard let movimiento else { return "Banco \(Formato.diaYMes(par.linea.fecha))" }
        let origen: String
        if movimiento.transferenciaPar != nil {
            origen = "Transferencia"
        } else {
            switch movimiento.origen {
            case .applePay: origen = "Apple Pay"
            case .manual: origen = "A mano"
            case .texto: origen = "Escrita"
            case .importacion: origen = "Extracto"
            case .recurrente: origen = "Recurrente"
            case .plan: origen = "Plan"
            case .ticket: origen = "Ticket"
            }
        }
        return "\(origen) \(Formato.diaYMes(movimiento.fecha)) · banco \(Formato.diaYMes(par.linea.fecha))"
    }
}
