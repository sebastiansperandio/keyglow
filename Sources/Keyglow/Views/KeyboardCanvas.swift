import AlloyFPSKit
import SwiftUI

/// Teclado interactivo: clic y arrastre para pintar, ⌥ clic para tomar un color.
struct KeyboardCanvas: View {
    @Environment(AppModel.self) private var model
    @State private var stroking = false

    /// Margen del chasis alrededor de las teclas, en unidades de tecla.
    private let margin: CGFloat = 0.5

    var body: some View {
        GeometryReader { geo in
            let g = Geometry(container: geo.size, margin: margin)
            ZStack(alignment: .topLeading) {
                Chassis(unit: g.unit)
                    .frame(width: g.chassis.width, height: g.chassis.height)
                    .offset(x: g.origin.x, y: g.origin.y)

                ForEach(AlloyFPSLayout.keys) { key in
                    let rect = g.rect(for: key)
                    KeycapView(
                        key: key,
                        color: model.currentColors[key.id] ?? .off,
                        legend: model.legend(for: key),
                        brightness: Double(model.brightness) / 100,
                        unit: g.unit,
                        isHovered: model.hoveredKey == key.id
                    )
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard let key = g.key(at: value.location) else { return }
                        if !stroking {
                            stroking = true
                            if NSEvent.modifierFlags.contains(.option) {
                                model.pickColor(key.id)
                                return
                            }
                            model.checkpoint()
                        }
                        if !NSEvent.modifierFlags.contains(.option) { model.paint(key.id) }
                    }
                    .onEnded { _ in
                        if stroking { model.finishStroke() }
                        stroking = false
                    }
            )
            .onContinuousHover { phase in
                switch phase {
                case .active(let p): model.hoveredKey = g.key(at: p)?.id
                case .ended: model.hoveredKey = nil
                }
            }
        }
        .aspectRatio((AlloyFPSLayout.size.width + margin * 2) / (AlloyFPSLayout.size.height + margin * 2), contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Teclado")
    }

    /// Conversión entre unidades de tecla y puntos de pantalla.
    struct Geometry {
        let unit: CGFloat
        let origin: CGPoint
        let margin: CGFloat
        let chassis: CGSize

        init(container: CGSize, margin: CGFloat) {
            let w = AlloyFPSLayout.size.width + margin * 2
            let h = AlloyFPSLayout.size.height + margin * 2
            unit = min(container.width / w, container.height / h)
            chassis = CGSize(width: w * unit, height: h * unit)
            origin = CGPoint(x: (container.width - chassis.width) / 2, y: (container.height - chassis.height) / 2)
            self.margin = margin
        }

        func rect(for key: KeyDefinition) -> CGRect {
            CGRect(x: origin.x + (margin + key.frame.minX) * unit,
                   y: origin.y + (margin + key.frame.minY) * unit,
                   width: key.frame.width * unit,
                   height: key.frame.height * unit)
        }

        func key(at point: CGPoint) -> KeyDefinition? {
            let u = CGPoint(x: (point.x - origin.x) / unit - margin, y: (point.y - origin.y) / unit - margin)
            return AlloyFPSLayout.keys.first { key in
                guard key.frame.contains(u) else { return false }
                if key.shape == .isoEnter {  // la parte inferior izquierda no es de la tecla
                    return !(u.y > key.frame.midY && u.x < key.frame.minX + 0.25)
                }
                return true
            }
        }
    }
}

/// Carcasa del teclado.
private struct Chassis: View {
    let unit: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: unit * 0.32, style: .continuous)
        shape
            .fill(LinearGradient(colors: [Color(white: 0.14), Color(white: 0.075)], startPoint: .top, endPoint: .bottom))
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
            )
            .shadow(color: .black.opacity(0.35), radius: unit * 0.6, y: unit * 0.3)
    }
}

/// Una tecla con su luz.
struct KeycapView: View {
    let key: KeyDefinition
    let color: RGB
    let legend: String
    var brightness: Double = 1
    let unit: CGFloat
    let isHovered: Bool

    var body: some View {
        let lit = !color.isOff
        let light = Color(color)
        let shape = KeyShape(kind: key.shape, cornerRadius: unit * 0.11)
        let face = KeyShape(kind: key.shape, cornerRadius: unit * 0.08)

        ZStack {
            // Luz que se escapa por debajo de la tecla.
            shape
                .fill(light)
                .padding(unit * 0.03)
                .blur(radius: unit * 0.16)
                .opacity(lit ? 0.25 + 0.65 * brightness : 0)

            // Cuerpo de la tecla.
            shape
                .fill(LinearGradient(colors: [Color(white: 0.17), Color(white: 0.085)], startPoint: .top, endPoint: .bottom))
                .padding(unit * 0.05)
                .shadow(color: .black.opacity(0.5), radius: unit * 0.03, y: unit * 0.03)

            // Cara superior.
            face
                .fill(LinearGradient(colors: [Color(white: 0.215), Color(white: 0.145)], startPoint: .top, endPoint: .bottom))
                .overlay(face.stroke(.white.opacity(0.06), lineWidth: 0.5))
                .padding(.init(top: unit * 0.085, leading: unit * 0.12, bottom: unit * 0.17, trailing: unit * 0.12))

            legendView(lit: lit, light: light)

            if isHovered {
                shape
                    .stroke(.white.opacity(0.75), lineWidth: 1.5)
                    .padding(unit * 0.05)
            }
        }
        .animation(.easeOut(duration: 0.12), value: color)
        .animation(.easeOut(duration: 0.12), value: brightness)
        .accessibilityElement()
        .accessibilityLabel(legend.isEmpty ? "Espacio" : legend)
    }

    @ViewBuilder
    private func legendView(lit: Bool, light: Color) -> some View {
        let isWord = legend.count > 1 && legend.unicodeScalars.allSatisfy { $0.properties.isLowercase || $0 == " " }
        Text(legend)
            .font(.system(size: unit * (isWord ? 0.165 : 0.27), weight: isWord ? .medium : .semibold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(lit ? Color(color.mixed(with: .white, 0.45)).opacity(0.55 + 0.45 * brightness) : Color(white: 0.42))
            .shadow(color: lit ? light.opacity(0.9) : .clear, radius: unit * 0.07)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isWord ? .bottomLeading : .center)
            .padding(.init(top: unit * 0.1, leading: unit * 0.2, bottom: unit * (isWord ? 0.24 : 0.2), trailing: unit * 0.2))
    }
}

/// Forma de una tecla: rectangular o Enter ISO (en forma de L invertida).
struct KeyShape: Shape {
    let kind: KeyDefinition.Shape
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        switch kind {
        case .rect:
            return Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
        case .isoEnter:
            // 1.5u arriba, 1.25u abajo, alineado a la derecha.
            let indent = rect.width * (0.25 / 1.5)
            let top = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height / 2)
            let bottom = CGRect(x: rect.minX + indent, y: rect.minY, width: rect.width - indent, height: rect.height)
            var p = Path()
            p.addRoundedRect(in: top, cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: .continuous)
            p.addRoundedRect(in: bottom, cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: .continuous)
            return p
        }
    }
}
