import Foundation

/// Cuánto se distinguen dos colores, con la fórmula de las pautas de accesibilidad (WCAG 2).
/// Los colores van como 0xRRGGBB.
public enum Contraste {
    /// Luminancia relativa: 0 para el negro, 1 para el blanco.
    public static func luminancia(_ rgb: UInt32) -> Double {
        func canal(_ valor: UInt32) -> Double {
            let fraccion = Double(valor & 0xFF) / 255
            return fraccion <= 0.04045 ? fraccion / 12.92 : pow((fraccion + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * canal(rgb >> 16) + 0.7152 * canal(rgb >> 8) + 0.0722 * canal(rgb)
    }

    /// La razón de contraste, de 1 (iguales) a 21 (negro sobre blanco). Un texto normal pide
    /// al menos 4,5; un símbolo o el borde de un control, al menos 3.
    public static func razon(_ uno: UInt32, _ otro: UInt32) -> Double {
        let clara = max(luminancia(uno), luminancia(otro))
        let oscura = min(luminancia(uno), luminancia(otro))
        return (clara + 0.05) / (oscura + 0.05)
    }
}

/// Los tonos de un acento. El **tinte** es el acento donde se ve sobre el fondo (símbolos,
/// enlaces, interruptores, la pestaña activa). El **relleno** es el fondo de un botón relleno,
/// que lleva texto encima: en claro es algo más oscuro que el tinte para que el texto blanco
/// se lea, y en oscuro es luminoso y lleva el texto en negro.
public struct TonosDeAcento: Equatable, Sendable {
    public let tinteClaro: UInt32
    public let tinteOscuro: UInt32
    public let rellenoClaro: UInt32
    public let rellenoOscuro: UInt32

    /// El texto que va sobre el relleno: blanco en claro, negro en oscuro.
    public static let textoClaro: UInt32 = 0xFFFFFF
    public static let textoOscuro: UInt32 = 0x000000

    /// Los fondos sobre los que se ve el tinte: el blanco y el gris agrupado del modo oscuro.
    public static let fondoClaro: UInt32 = 0xFFFFFF
    public static let fondoOscuro: UInt32 = 0x1C1C1E

    public init(tinteClaro: UInt32, tinteOscuro: UInt32, rellenoClaro: UInt32, rellenoOscuro: UInt32) {
        self.tinteClaro = tinteClaro
        self.tinteOscuro = tinteOscuro
        self.rellenoClaro = rellenoClaro
        self.rellenoOscuro = rellenoOscuro
    }
}

/// El color de acento que elige el usuario en Ajustes → Apariencia. No hay rojo: DESIGN.md lo
/// reserva para lo negativo (un saldo en rojo, un gasto por encima del ingreso), y de acento
/// lo pintaba todo de ese color.
public enum ColorAcento: String, CaseIterable, Identifiable, Sendable {
    case verde, azul, indigo, morado, rosa, naranja, ambar, menta, grafito

    public var id: String { rawValue }

    public var nombre: String {
        switch self {
        case .verde: "Verde EconoMy"
        case .azul: "Azul"
        case .indigo: "Índigo"
        case .morado: "Morado"
        case .rosa: "Rosa"
        case .naranja: "Naranja"
        case .ambar: "Ámbar"
        case .menta: "Menta"
        case .grafito: "Grafito"
        }
    }

    /// Los tintes son los de DESIGN.md (el verde de marca) y los del sistema; Naranja, Ámbar y
    /// Menta van más oscuros en claro porque los del sistema no llegan a 3:1 sobre blanco.
    public var tonos: TonosDeAcento {
        switch self {
        case .verde:
            TonosDeAcento(tinteClaro: 0x0A8C73, tinteOscuro: 0x1FAE8F, rellenoClaro: 0x087A64, rellenoOscuro: 0x1FAE8F)
        case .azul:
            TonosDeAcento(tinteClaro: 0x007AFF, tinteOscuro: 0x0A84FF, rellenoClaro: 0x0A6CDB, rellenoOscuro: 0x0A84FF)
        case .indigo:
            TonosDeAcento(tinteClaro: 0x5856D6, tinteOscuro: 0x5E5CE6, rellenoClaro: 0x5856D6, rellenoOscuro: 0x7D7AFF)
        case .morado:
            TonosDeAcento(tinteClaro: 0xAF52DE, tinteOscuro: 0xBF5AF2, rellenoClaro: 0x9B40CC, rellenoOscuro: 0xBF5AF2)
        case .rosa:
            TonosDeAcento(tinteClaro: 0xFF2D55, tinteOscuro: 0xFF375F, rellenoClaro: 0xD91A45, rellenoOscuro: 0xFF375F)
        case .naranja:
            TonosDeAcento(tinteClaro: 0xC25E00, tinteOscuro: 0xFF9F0A, rellenoClaro: 0xB35600, rellenoOscuro: 0xFF9F0A)
        case .ambar:
            TonosDeAcento(tinteClaro: 0x9A6B00, tinteOscuro: 0xFFCC00, rellenoClaro: 0x9A6B00, rellenoOscuro: 0xFFCC00)
        case .menta:
            TonosDeAcento(tinteClaro: 0x00837D, tinteOscuro: 0x63E6E2, rellenoClaro: 0x00837D, rellenoOscuro: 0x63E6E2)
        case .grafito:
            TonosDeAcento(tinteClaro: 0x8E8E93, tinteOscuro: 0x8E8E93, rellenoClaro: 0x6C6C70, rellenoOscuro: 0x8E8E93)
        }
    }
}
