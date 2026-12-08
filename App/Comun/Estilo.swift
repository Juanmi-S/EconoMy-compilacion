import EconoMyCore
import SwiftUI
import UIKit

enum Estilo {
    /// Color de la marca (DESIGN.md): más oscuro con «Aumentar contraste».
    static let marca = Color(claro: 0x0A8C73, oscuro: 0x1FAE8F, contrasteAlto: 0x087A64)

    /// Importes que entran. Fijo: no cambia con el acento (5,3:1 sobre blanco).
    static let ingreso = Color(claro: 0x087A64, oscuro: 0x1FAE8F)

    // Gráficas (DESIGN.md): ingresos en Ingreso y gastos en gris; el rojo, solo para el
    // saldo negativo. Las cifras van siempre escritas además de dibujadas.
    static let serieIngresos = ingreso
    static let serieGastos = Color(claro: 0x8E8E93, oscuro: 0x98989D)
    /// Polo negativo de las gráficas divergentes (gastaste más de lo que ingresaste).
    static let negativo = Color(claro: 0xEC4647, oscuro: 0xEB6263)

    static let iconosCategoria = [
        "house.fill", "bolt.fill", "cart.fill", "fork.knife", "car.fill", "cross.case.fill",
        "ticket.fill", "bag.fill", "repeat", "airplane", "book.fill", "gift.fill",
        "building.columns.fill", "ellipsis.circle.fill", "briefcase.fill", "percent",
        "arrow.down.circle.fill", "plus.circle.fill", "pawprint.fill", "dumbbell.fill",
        "tshirt.fill", "wrench.and.screwdriver.fill", "graduationcap.fill", "heart.fill",
        "fuelpump.fill", "tram.fill", "cup.and.saucer.fill", "gamecontroller.fill",
        "phone.fill", "wifi", "drop.fill", "sparkles",
    ]

    /// Paleta sobria (DESIGN.md): los mismos tonos, más apagados. Es lo que se ofrece al crear
    /// una categoría.
    static let coloresCategoria = [
        "#4E8F64", "#47909B", "#4F78A8", "#5E5EA8", "#8A64A8", "#B5586E",
        "#B5524A", "#B8723F", "#A08530", "#8C7B6B", "#3E8E88", "#7C7C80",
    ]

    /// Los colores vivos de antes y su versión sobria: las categorías guardadas con un color
    /// antiguo se ven ya con la paleta nueva sin tocar los datos.
    static let tonoSobrio: [String: String] = [
        "#A2845E": "#8C7B6B", "#FFCC00": "#A08530", "#34C759": "#4E8F64", "#FF9500": "#B8723F",
        "#007AFF": "#4F78A8", "#FF3B30": "#B5524A", "#AF52DE": "#8A64A8", "#FF2D55": "#B5586E",
        "#5856D6": "#5E5EA8", "#32ADE6": "#4F8FAF", "#00C7BE": "#3E8E88", "#FF6482": "#B86E80",
        "#30B0C7": "#47909B", "#8E8E93": "#7C7C80",
    ]

    /// Nombre de cada icono que se puede elegir (en una categoría o en una meta), para
    /// VoiceOver: sin él, lee el nombre interno del símbolo, en inglés.
    static let nombresDeIcono = [
        "house.fill": "Casa", "bolt.fill": "Rayo", "cart.fill": "Carrito", "fork.knife": "Cubiertos",
        "car.fill": "Coche", "cross.case.fill": "Botiquín", "ticket.fill": "Entrada", "bag.fill": "Bolsa",
        "repeat": "Flechas en círculo", "airplane": "Avión", "book.fill": "Libro", "gift.fill": "Regalo",
        "building.columns.fill": "Banco", "ellipsis.circle.fill": "Puntos suspensivos",
        "briefcase.fill": "Maletín", "percent": "Porcentaje", "arrow.down.circle.fill": "Flecha hacia abajo",
        "plus.circle.fill": "Signo más", "pawprint.fill": "Huella", "dumbbell.fill": "Pesa",
        "tshirt.fill": "Camiseta", "wrench.and.screwdriver.fill": "Herramientas",
        "graduationcap.fill": "Birrete", "heart.fill": "Corazón", "fuelpump.fill": "Surtidor",
        "tram.fill": "Tranvía", "cup.and.saucer.fill": "Taza", "gamecontroller.fill": "Mando",
        "phone.fill": "Teléfono", "wifi": "Wifi", "drop.fill": "Gota", "sparkles": "Destellos",
        "target": "Diana", "laptopcomputer": "Portátil", "tag.fill": "Etiqueta",
    ]

    static func nombreDeIcono(_ simbolo: String) -> String {
        nombresDeIcono[simbolo] ?? "Icono"
    }

    /// Nombre de cada color de la paleta, para VoiceOver.
    static func nombreDeColor(_ hex: String) -> String {
        let nombres = [
            "#4E8F64": "Verde", "#47909B": "Azul verdoso", "#4F78A8": "Azul", "#5E5EA8": "Índigo",
            "#8A64A8": "Morado", "#B5586E": "Rosa", "#B5524A": "Rojo", "#B8723F": "Naranja",
            "#A08530": "Mostaza", "#8C7B6B": "Marrón", "#3E8E88": "Turquesa", "#7C7C80": "Gris",
        ]
        let sobrio = tonoSobrio[hex.uppercased()] ?? hex.uppercased()
        return nombres[sobrio] ?? "Color"
    }
}

extension Color {
    /// Color que cambia entre modo claro y oscuro, y con «Aumentar contraste» si se indica.
    init(claro: UInt32, oscuro: UInt32, contrasteAlto: UInt32? = nil) {
        self.init(uiColor: UIColor { rasgos in
            let valor: UInt32 = if rasgos.userInterfaceStyle == .dark {
                oscuro
            } else if rasgos.accessibilityContrast == .high, let contrasteAlto {
                contrasteAlto
            } else {
                claro
            }
            return UIColor(
                red: CGFloat((valor >> 16) & 0xFF) / 255,
                green: CGFloat((valor >> 8) & 0xFF) / 255,
                blue: CGFloat(valor & 0xFF) / 255,
                alpha: 1)
        })
    }

    /// Color de una categoría: el tono sobrio en claro y, en oscuro, el mismo con un 30 % de blanco.
    init(categoria hex: String) {
        let sobrio = Estilo.tonoSobrio[hex.uppercased()] ?? hex
        let valor = UInt32(sobrio.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x7C7C80
        func aclarado(_ canal: UInt32) -> UInt32 { UInt32((Double(canal) * 0.7 + 255 * 0.3).rounded()) }
        let oscuro = aclarado((valor >> 16) & 0xFF) << 16 | aclarado((valor >> 8) & 0xFF) << 8 | aclarado(valor & 0xFF)
        self.init(claro: valor, oscuro: oscuro)
    }
}

extension TipoCuenta {
    var nombre: String {
        switch self {
        case .corriente: "Cuenta corriente"
        case .remunerada: "Cuenta remunerada"
        case .efectivo: "Efectivo"
        case .inversion: "Inversión"
        case .prestamo: "Préstamo"
        }
    }

    var icono: String {
        switch self {
        case .corriente: "building.columns"
        case .remunerada: "percent"
        case .efectivo: "banknote"
        case .inversion: "chart.line.uptrend.xyaxis"
        case .prestamo: "creditcard"
        }
    }
}

extension TipoDeProducto {
    var nombre: String {
        switch self {
        case .alimentacion: "Alimentación"
        case .bebidas: "Bebidas"
        case .limpiezaYHogar: "Limpieza y hogar"
        case .higieneYBelleza: "Higiene y belleza"
        case .bebe: "Bebé"
        case .mascotas: "Mascotas"
        case .otros: "Otros"
        }
    }

    var icono: String {
        switch self {
        case .alimentacion: "carrot.fill"
        case .bebidas: "waterbottle.fill"
        case .limpiezaYHogar: "bubbles.and.sparkles.fill"
        case .higieneYBelleza: "drop.fill"
        case .bebe: "figure.and.child.holdinghands"
        case .mascotas: "pawprint.fill"
        case .otros: "bag.fill"
        }
    }

    var color: String {
        switch self {
        case .alimentacion: "#4E8F64"
        case .bebidas: "#4F8FAF"
        case .limpiezaYHogar: "#5E5EA8"
        case .higieneYBelleza: "#B5586E"
        case .bebe: "#B8723F"
        case .mascotas: "#8C7B6B"
        case .otros: "#7C7C80"
        }
    }
}

extension GrupoCategoria {
    var nombre: String {
        switch self {
        case .necesidades: "Necesidades"
        case .caprichos: "Caprichos"
        case .ahorro: "Ahorro"
        case .ingresos: "Ingresos"
        }
    }
}

extension String {
    var limpio: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var conMayuscula: String { prefix(1).uppercased() + dropFirst() }
}
