import EconoMyCore
import PDFKit
import SwiftUI

/// Detalle de un ticket guardado: productos, reparto por tipo y el original.
struct VistaTicket: View {
    let guardado: TicketGuardado
    @Environment(\.dismiss) private var cerrar
    @State private var verOriginal = false
    @State private var confirmarBorrado = false
    /// Lo que se borra cuando esta pantalla ya se ha ido.
    @State private var porBorrar: Borrable?

    var body: some View {
        Group {
            if let ticket = guardado.ticket {
                List {
                    Section {
                        LabeledContent("Comercio", value: ticket.comercio)
                        LabeledContent("Fecha", value: ticket.fecha.map { Formato.fechaCorta($0) } ?? "Sin fecha")
                        LabeledContent("Total") {
                            Text(Formato.dinero(ticket.total)).fontWeight(.semibold)
                        }
                        if let ultimos4 = ticket.ultimos4Tarjeta {
                            LabeledContent("Tarjeta", value: "··\(ultimos4)")
                        }
                        if ticket.descuentosGlobales < 0 {
                            LabeledContent("Cupones", value: Formato.dinero(ticket.descuentosGlobales))
                        }
                    }
                    if !ticket.lineas.isEmpty {
                        Section("Por tipo de producto") {
                            ForEach(AnalisisDeProductos.gastoPorTipo(de: [ticket])) { fila in
                                FilaAdaptable {
                                    HStack(spacing: 12) {
                                        IconoCategoria(icono: fila.tipo.icono, color: fila.tipo.color, tamano: 28)
                                        Text(fila.tipo.nombre)
                                    }
                                } cifra: {
                                    Text(Formato.dinero(fila.gasto)).monospacedDigit()
                                }
                            }
                        }
                        Section("Productos (\(ticket.lineas.count))") {
                            ForEach(Array(ticket.lineas.enumerated()), id: \.offset) { _, linea in
                                FilaProductoTicket(linea: linea)
                            }
                        }
                    }
                }
            } else {
                ContentUnavailableView("Ticket ilegible", systemImage: "doc.text")
            }
        }
        .navigationTitle("Ticket")
        .tituloDePantalla()
        .toolbar {
            if guardado.archivo != nil {
                Button("Ver original") { verOriginal = true }
            }
            Button("Borrar ticket", systemImage: "trash", role: .destructive) { confirmarBorrado = true }
        }
        .confirmationDialog("¿Borrar el ticket?", isPresented: $confirmarBorrado, titleVisibility: .visible) {
            Button("Borrar ticket", role: .destructive) {
                // Primero se sale y después se borra: borrarlo con el ticket en pantalla cierra la app.
                porBorrar = .ticket(guardado.id)
                cerrar()
            }
        } message: {
            Text("Se borran sus productos y el original. La transacción se queda como está.")
        }
        .borraAlSalir(porBorrar)
        .sheet(isPresented: $verOriginal) {
            NavigationStack {
                VistaOriginal(datos: guardado.archivo ?? Data(), tipo: guardado.tipoArchivo)
                    .navigationTitle("Original")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        Button("Cerrar") { verOriginal = false }
                    }
            }
        }
    }
}
