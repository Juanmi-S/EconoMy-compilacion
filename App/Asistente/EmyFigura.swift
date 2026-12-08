import EconoMyCore
import SwiftUI

/// Emy: una calculadora con la cara en la pantalla, brazos y piernas. Seis poses, cada una con
/// su animación (parpadeo, saludo, puntos que se encienden, teclas, salto). Se dibuja en un
/// lienzo de 120 × 120 y se para con «Reducir movimiento».
struct EmyFigura: View {
    let pose: PoseEmy
    var tamano: CGFloat = 104
    var animada = true

    @Environment(\.accessibilityReduceMotion) private var reducirMovimiento

    var body: some View {
        let mover = animada && !reducirMovimiento
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !mover)) { linea in
            let tiempo = mover ? linea.date.timeIntervalSinceReferenceDate : 0
            Canvas { contexto, lienzo in
                EmyDibujo(contexto: contexto, escala: lienzo.width / 120, tiempo: tiempo, animada: mover)
                    .dibujar(pose)
            }
        }
        .frame(width: tamano, height: tamano)
        .accessibilityHidden(true)
    }
}

/// El dibujo, parte a parte, con las mismas coordenadas que docs/emy.svg.
private struct EmyDibujo {
    var contexto: GraphicsContext
    let escala: CGFloat
    let tiempo: Double
    let animada: Bool

    static let tinta = Color(red: 0.063, green: 0.125, blue: 0.11)
    static let pantalla = Color(red: 0.914, green: 0.965, blue: 0.945)
    let cuerpo = GraphicsContext.Shading.color(.accentColor)

    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * escala, y: y * escala) }
    func r(_ x: CGFloat, _ y: CGFloat, _ ancho: CGFloat, _ alto: CGFloat) -> CGRect {
        CGRect(x: x * escala, y: y * escala, width: ancho * escala, height: alto * escala)
    }

    /// Fase de 0 a 1 de un ciclo de `periodo` segundos, con un retraso.
    func fase(_ periodo: Double, retraso: Double = 0) -> Double {
        guard animada else { return 0 }
        let valor = (tiempo - retraso).truncatingRemainder(dividingBy: periodo) / periodo
        return valor < 0 ? valor + 1 : valor
    }

    func dibujar(_ pose: PoseEmy) {
        var lienzo = contexto
        if pose == .celebra {
            // Saltito: sube y baja en la primera mitad del ciclo.
            let f = fase(0.9)
            lienzo.translateBy(x: 0, y: f < 0.4 ? -7 * escala * sin(f / 0.4 * .pi) : 0)
        }
        let dibujo = EmyDibujo(contexto: lienzo, escala: escala, tiempo: tiempo, animada: animada)
        dibujo.piernas()
        switch pose {
        case .saluda:
            dibujo.brazoQuieto(izquierdo: true)
            dibujo.brazoQueSaluda()
            dibujo.cuerpoYPantalla()
            dibujo.ojos()
            dibujo.sonrisa()
            dibujo.teclas()
        case .piensa:
            dibujo.brazoQuieto(izquierdo: true)
            dibujo.cuerpoYPantalla()
            dibujo.ojos(alto: 8, y: 31)
            dibujo.puntosQuePiensan()
            dibujo.teclas()
            dibujo.brazo(desde: (97, 72), control: (110, 66), hasta: (101, 54), mano: (99, 51))
        case .calcula:
            dibujo.brazoQuieto(izquierdo: true)
            dibujo.brazoQuieto(izquierdo: false)
            dibujo.cuerpoYPantalla()
            dibujo.ojos(alto: 7, y: 36)
            dibujo.barraQueCarga()
            dibujo.teclas(iluminadas: true)
        case .explica:
            dibujo.brazoQuieto(izquierdo: true)
            let empuje: CGFloat = animada ? 3 * sin(fase(1.4) * 2 * .pi) : 0
            dibujo.brazo(desde: (97, 66), control: (104, 62), hasta: (110 + empuje, 61), mano: (112 + empuje, 61))
            dibujo.cuerpoYPantalla()
            dibujo.ojos()
            dibujo.sonrisa()
            dibujo.teclas()
        case .celebra:
            dibujo.brazo(desde: (23, 64), control: (10, 56), hasta: (9, 40), mano: (9, 37))
            dibujo.brazo(desde: (97, 64), control: (110, 56), hasta: (111, 40), mano: (111, 37))
            dibujo.cuerpoYPantalla()
            dibujo.caraFeliz()
            dibujo.teclas()
        case .encoge:
            dibujo.brazo(desde: (23, 72), control: (12, 72), hasta: (8, 60), mano: (7, 57))
            dibujo.brazo(desde: (97, 72), control: (108, 72), hasta: (112, 60), mano: (113, 57))
            dibujo.cuerpoYPantalla()
            dibujo.ojos(alto: 10, y: 34)
            dibujo.bocaDudosa()
            dibujo.teclas()
        }
    }

    // MARK: Partes

    func piernas() {
        var trazo = Path()
        for x in [46.0, 74] {
            trazo.move(to: p(x, 104))
            trazo.addLine(to: p(x, 111))
        }
        contexto.stroke(trazo, with: cuerpo, style: StrokeStyle(lineWidth: 6 * escala, lineCap: .round))
        for x in [44.0, 76] {
            contexto.fill(Path(ellipseIn: r(x - 8, 109, 16, 8)), with: cuerpo)
        }
    }

    func brazo(desde: (CGFloat, CGFloat), control: (CGFloat, CGFloat), hasta: (CGFloat, CGFloat), mano: (CGFloat, CGFloat)) {
        var trazo = Path()
        trazo.move(to: p(desde.0, desde.1))
        trazo.addQuadCurve(to: p(hasta.0, hasta.1), control: p(control.0, control.1))
        contexto.stroke(trazo, with: cuerpo, style: StrokeStyle(lineWidth: 6 * escala, lineCap: .round))
        contexto.fill(Path(ellipseIn: r(mano.0 - 5.2, mano.1 - 5.2, 10.4, 10.4)), with: cuerpo)
    }

    func brazoQuieto(izquierdo: Bool) {
        if izquierdo {
            brazo(desde: (23, 70), control: (12, 78), hasta: (12, 90), mano: (12, 92))
        } else {
            brazo(desde: (97, 70), control: (108, 78), hasta: (108, 90), mano: (108, 92))
        }
    }

    /// La mano derecha arriba, moviéndose desde el hombro.
    func brazoQueSaluda() {
        var giro = contexto
        let angulo = animada ? -14 * (1 - cos(fase(1.1) * 2 * .pi)) / 2 : 0
        giro.translateBy(x: 97 * escala, y: 66 * escala)
        giro.rotate(by: .degrees(angulo))
        giro.translateBy(x: -97 * escala, y: -66 * escala)
        EmyDibujo(contexto: giro, escala: escala, tiempo: tiempo, animada: animada)
            .brazo(desde: (97, 66), control: (109, 58), hasta: (111, 44), mano: (111, 41))
    }

    func cuerpoYPantalla() {
        contexto.fill(Path(roundedRect: r(22, 12, 76, 94), cornerRadius: 24 * escala), with: cuerpo)
        contexto.fill(Path(roundedRect: r(30, 21, 60, 45), cornerRadius: 12 * escala), with: .color(Self.pantalla))
    }

    /// Ojos de pantalla digital, con un parpadeo cada 4,5 s.
    func ojos(alto: CGFloat = 12, y: CGFloat = 33) {
        let f = fase(4.5)
        let cierre: CGFloat = (0.92...0.98).contains(f) ? 0.12 : 1
        let altoFinal = alto * cierre
        let centro = y + alto / 2
        for x in [45.0, 68] {
            contexto.fill(
                Path(roundedRect: r(x, centro - altoFinal / 2, 7, max(altoFinal, 1)), cornerRadius: min(3.5, altoFinal / 2) * escala),
                with: .color(Self.tinta))
        }
    }

    func sonrisa() {
        var trazo = Path()
        trazo.move(to: p(51, 52))
        trazo.addQuadCurve(to: p(69, 52), control: p(60, 59))
        contexto.stroke(trazo, with: .color(Self.tinta), style: StrokeStyle(lineWidth: 3.4 * escala, lineCap: .round))
    }

    func caraFeliz() {
        var ojos = Path()
        for x in [44.0, 66] {
            ojos.move(to: p(x, 44))
            ojos.addLine(to: p(x + 5, 37))
            ojos.addLine(to: p(x + 10, 44))
        }
        contexto.stroke(ojos, with: .color(Self.tinta), style: StrokeStyle(lineWidth: 3.4 * escala, lineCap: .round, lineJoin: .round))
        var boca = Path()
        boca.move(to: p(50, 50))
        boca.addLine(to: p(70, 50))
        boca.addQuadCurve(to: p(50, 50), control: p(60, 68))
        contexto.fill(boca, with: .color(Self.tinta))
    }

    func bocaDudosa() {
        var trazo = Path()
        trazo.move(to: p(51, 55))
        trazo.addQuadCurve(to: p(60, 55), control: p(55.5, 51))
        trazo.addQuadCurve(to: p(69, 55), control: p(64.5, 59))
        contexto.stroke(trazo, with: .color(Self.tinta), style: StrokeStyle(lineWidth: 3.4 * escala, lineCap: .round))
    }

    /// Tres puntos en la pantalla que se encienden por turnos.
    func puntosQuePiensan() {
        for (indice, x) in [50.0, 60, 70].enumerated() {
            let f = fase(1.2, retraso: Double(indice) * 0.2)
            let opacidad = animada ? (f < 0.3 ? 0.2 + 0.8 * f / 0.3 : f < 0.6 ? 1 - 0.8 * (f - 0.3) / 0.3 : 0.2) : 1
            contexto.fill(Path(ellipseIn: r(x - 3, 49, 6, 6)), with: .color(Self.tinta.opacity(opacidad)))
        }
    }

    /// Una barra que se llena una y otra vez mientras hace cuentas.
    func barraQueCarga() {
        contexto.fill(Path(roundedRect: r(42, 52, 36, 6), cornerRadius: 3 * escala), with: .color(Self.tinta.opacity(0.15)))
        let f = fase(1.6)
        let ancho = animada ? 36 * max(0.05, min(1, f / 0.8)) : 36
        contexto.fill(Path(roundedRect: r(42, 52, ancho, 6), cornerRadius: 3 * escala), with: .color(Self.tinta))
    }

    func teclas(iluminadas: Bool = false) {
        let retrasos = [0, 0.5, 0.2, 0.8, 0.4, 1.0]
        var indice = 0
        for x in [38.0, 54, 70] {
            for y in [76.0, 90] {
                var opacidad = 0.85
                if iluminadas && animada {
                    let f = fase(1.2, retraso: retrasos[indice])
                    opacidad = f < 0.15 ? 0.85 - 0.5 * f / 0.15 : f < 0.3 ? 0.35 + 0.5 * (f - 0.15) / 0.15 : 0.85
                }
                contexto.fill(Path(roundedRect: r(x, y, 12, 8), cornerRadius: 4 * escala), with: .color(.white.opacity(opacidad)))
                indice += 1
            }
        }
    }
}
