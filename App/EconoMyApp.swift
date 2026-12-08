import EconoMyCore
import SwiftData
import SwiftUI

@main
struct EconoMyApp: App {
    private let modo: ModoArranque
    private let contenedor: ModelContainer

    init() {
        let modo = ModoArranque.actual
        self.modo = modo
        // Capturas y pruebas trabajan en memoria: nunca abren la base de datos real.
        contenedor = modo.enMemoria ? Almacen.crearContenedor(enMemoria: true) : Almacen.compartido
        #if DEBUG
        if modo == .pruebas {
            AjustesDePrueba.aplicar()
        }
        if modo.conDatosDeEjemplo(configurada: UserDefaults.standard.bool(forKey: "configuracionCompletada")) {
            DatosDemo.cargar(en: contenedor.mainContext)
            // `-tarjetaDePrueba <nombre>`: un pago con Apple Pay con una tarjeta que no es de ninguna cuenta.
            if modo == .pruebas, let tarjeta = UserDefaults.standard.string(forKey: "tarjetaDePrueba") {
                DatosDemo.pagoConTarjeta(tarjeta, en: contenedor.mainContext)
            }
        }
        #endif
        Avisos.preparar()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if modo == .anfitrion {
                    // Pruebas unitarias en marcha: la app solo les presta el proceso.
                    Color.clear
                } else if !modo.enMemoria, let fallo = Almacen.fallo {
                    VistaFalloDelAlmacen(
                        fallo: fallo, archivos: Almacen.archivos(), copiaAnterior: Almacen.copiaDeAntesDeMigrar())
                } else {
                    VistaRaiz(modo: modo)
                        .onAppear { Arranque.primeraPantalla(modo: modo) }
                }
            }
            .environment(\.locale, Formato.es)
            .environment(\.calendar, Calendar.madrid)
            .environment(\.timeZone, Calendar.madrid.timeZone)
        }
        .modelContainer(contenedor)
    }
}
