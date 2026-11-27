import AlloyFPSKit
import AppKit
import SwiftUI

extension Color {
    init(_ rgb: RGB) {
        self.init(.sRGB, red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255)
    }
}

extension RGB {
    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        func c(_ v: CGFloat) -> UInt8 { UInt8(max(0, min(255, (v * 255).rounded()))) }
        self.init(c(ns.redComponent), c(ns.greenComponent), c(ns.blueComponent))
    }

    func mixed(with other: RGB, _ t: Double) -> RGB {
        func m(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((Double(a) * (1 - t) + Double(b) * t).rounded()) }
        return RGB(m(r, other.r), m(g, other.g), m(b, other.b))
    }
}

/// Paleta pensada para LEDs: colores saturados que se ven bien en el teclado.
enum Palette {
    static let colors: [(name: String, rgb: RGB)] = [
        ("Rojo", RGB(255, 0, 0)), ("Naranja", RGB(255, 70, 0)), ("Ámbar", RGB(255, 150, 0)),
        ("Amarillo", RGB(255, 230, 0)), ("Lima", RGB(120, 255, 0)), ("Verde", RGB(0, 255, 40)),
        ("Menta", RGB(0, 255, 150)), ("Cian", RGB(0, 220, 255)), ("Azul", RGB(0, 70, 255)),
        ("Índigo", RGB(90, 0, 255)), ("Violeta", RGB(190, 0, 255)), ("Rosa", RGB(255, 0, 130)),
        ("Blanco", RGB(255, 255, 255)), ("Apagado", RGB(0, 0, 0)),
    ]
}

/// Muestra circular de color.
struct Swatch: View {
    let color: RGB
    var isSelected = false
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            Circle().fill(Color(color))
            if color.isOff {
                Circle().strokeBorder(.secondary.opacity(0.5), lineWidth: 1)
                Rectangle().fill(.secondary.opacity(0.6)).frame(width: 1.2, height: size * 0.8).rotationEffect(.degrees(45))
            } else {
                Circle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5)
            }
        }
        .frame(width: size, height: size)
        .padding(3)
        .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2).opacity(isSelected ? 1 : 0))
        .contentShape(Circle())
    }
}

/// Miniatura del teclado para la barra lateral.
struct MiniKeyboard: View {
    let colors: KeyColors

    var body: some View {
        Canvas { ctx, size in
            let unit = min(size.width / AlloyFPSLayout.size.width, size.height / AlloyFPSLayout.size.height)
            let ox = (size.width - AlloyFPSLayout.size.width * unit) / 2
            let oy = (size.height - AlloyFPSLayout.size.height * unit) / 2
            for key in AlloyFPSLayout.keys {
                let r = CGRect(x: ox + key.frame.minX * unit, y: oy + key.frame.minY * unit,
                               width: key.frame.width * unit, height: key.frame.height * unit)
                    .insetBy(dx: unit * 0.09, dy: unit * 0.09)
                let c = colors[key.id] ?? .off
                ctx.fill(Path(roundedRect: r, cornerRadius: unit * 0.15),
                         with: .color(c.isOff ? Color(white: 0.25) : Color(c)))
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(white: 0.09)))
        .accessibilityHidden(true)
    }
}
