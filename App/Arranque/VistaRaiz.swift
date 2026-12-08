import EconoMyCore
import SwiftUI
import UIKit

/// Decide qué se ve: configuración inicial o la app, siempre detrás de Face ID (PRD, SEG-1).
struct VistaRaiz: View {
    let modo: ModoArranque

    @AppStorage("configuracionCompletada") private var configuracionCompletada = false
    @AppStorage("bloqueoActivado") private var bloqueoActivado = true
    @AppStorage(ColorAcento.clave) private var acento: ColorAcento = .verde
    @Environment(\.scenePhase) private var fase
    @Environment(\.modelContext) private var contexto
    /// El bloqueo y el velo, que se pintan en una ventana propia por encima de las hojas.
    @State private var bloqueo = Bloqueo.compartido

    /// Los errores al guardar o al leer, que se enseñan en una alerta.
    @State private var errores = ErroresDeGuardado.compartido
    /// Cambia cuando se sustituyen todos los datos: las pantallas se vuelven a montar.
    @State private var reinicio = ReinicioDePantallas.compartido

    var body: some View {
        Group {
            switch modo {
            case .capturas(let pantalla):
                capturas(pantalla)
            case .normal, .pruebas:
                contenido
            case .anfitrion:
                EmptyView()
            }
        }
        .tint(acento.color)
    }

    /// Las capturas solo existen en depuración.
    @ViewBuilder
    private func capturas(_ pantalla: String) -> some View {
        #if DEBUG
        VistaCapturas(pantalla: pantalla)
        #else
        EmptyView()
        #endif
    }

    private var contenido: some View {
        ZStack {
            if configuracionCompletada {
                VistaPrincipal()
                    .id(reinicio.generacion)
            } else {
                VistaConfiguracionInicial()
            }
            // Solo hasta que la ventana del bloqueo está puesta (el primer instante).
            if !bloqueo.conVentana {
                if bloqueo.estado.bloqueada {
                    VistaBloqueo(desbloquear: { bloqueo.pedirIdentificacion() })
                } else if fase != .active {
                    VistaVelo()
                }
            }
        }
        .onAppear {
            let escena = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            bloqueo.conectar(a: escena)
        }
        .alert(
            errores.titulo,
            isPresented: Binding(get: { errores.mensaje != nil }, set: { if !$0 { errores.mensaje = nil } })
        ) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(errores.mensaje ?? "")
        }
        .task {
            bloqueo.arrancar()
            ProteccionEnReposo.aplicarEnSegundoPlano()
            CopiaAutomatica.borrarLasAntiguasEnSegundoPlano()
            // El paso a activa del arranque pide otra vuelta: solo se hace una.
            await TrabajosDeArranque.compartido.vuelta(contexto: contexto)
        }
        .onChange(of: fase) { _, nueva in
            // Con la ventana puesta, el bloqueo sigue por su cuenta los avisos de la escena.
            if !bloqueo.conVentana {
                switch nueva {
                case .background: bloqueo.pasaAlFondo()
                case .inactive: bloqueo.seDesactiva()
                case .active: bloqueo.seActiva()
                @unknown default: break
                }
            }
            switch nueva {
            case .background:
                // Cada cambio se guarda donde se hace. Esto es la red: si alguno quedara sin
                // guardar, se guarda aquí, y si falla se dice al volver.
                if contexto.hasChanges { contexto.guardar() }
                // Lo que se ha creado en esta visita (el primer ticket, la red de una restauración)
                // queda protegido antes de que el iPhone se bloquee.
                ProteccionEnReposo.aplicarEnSegundoPlano()
                // Las copias de «Abrir en EconoMy» que hayan quedado sin borrar.
                BuzonDeEntrada.vaciarEnSegundoPlano()
            case .active:
                // Solo lo que toca: los pagos que llegaron del Atajo sin categoría, enseguida;
                // lo que solo cambia con el día, una vez al día.
                Task { await TrabajosDeArranque.compartido.vuelta(contexto: contexto) }
            default:
                break
            }
        }
        .onChange(of: reinicio.generacion) {
            // Se han sustituido todos los datos (una copia restaurada): todo vuelve a tocar.
            TrabajosDeArranque.compartido.olvidar()
            Task { await TrabajosDeArranque.compartido.vuelta(contexto: contexto) }
        }
        .onChange(of: configuracionCompletada) { _, completada in
            // El bloqueo empieza a contar al terminar la configuración, sin bloquear en el momento.
            if completada { bloqueo.activar(bloqueoActivado) }
        }
    }
}
