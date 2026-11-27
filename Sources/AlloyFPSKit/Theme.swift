import CoreGraphics
import Foundation

/// Un tema de colores para el teclado, definido en JSON (ver `docs/THEMES.md`).
///
/// Las capas se aplican en este orden, cada una encima de la anterior:
/// `background` → `gradient` → `rows` → `zones` → `keys`.
public struct Theme: Codable, Hashable, Identifiable, Sendable {
    public var id: String { name }

    public let name: String
    public let description: String
    /// Para agrupar en la galería, por ejemplo "Juegos" o "Ambientes".
    public let category: String?
    public let background: String?
    public let gradient: Gradient?
    /// Hasta 6 colores, de la fila de F1–F12 (0) a la de la barra espaciadora (5). `null` deja la fila igual.
    public let rows: [String?]?
    /// Zona → color. Zonas: letters, numbers, symbols, editing, wasd, function, modifiers, navigation, arrows, numpad.
    public let zones: [String: String]?
    /// Tecla → color. Nombres en `AlloyFPSLayout.keyNames` (por ejemplo "w", "f1", "space", "num+").
    public let keys: [String: String]?

    public struct Gradient: Codable, Hashable, Sendable {
        public enum Direction: String, Codable, Sendable { case horizontal, vertical, diagonal }
        public let direction: Direction
        /// Colores de izquierda a derecha (o de arriba a abajo).
        public let colors: [String]
        /// `false` para franjas definidas en vez de una transición suave.
        public let smooth: Bool?
    }

    public enum ThemeError: LocalizedError, Equatable {
        case invalidColor(String)
        case unknownKey(String)
        case unknownZone(String)
        case tooManyRows(Int)

        public var errorDescription: String? {
            switch self {
            case .invalidColor(let c): "Color inválido: \(c). Usa el formato #RRGGBB."
            case .unknownKey(let k): "Tecla desconocida: \(k)."
            case .unknownZone(let z): "Zona desconocida: \(z)."
            case .tooManyRows(let n): "El teclado tiene 6 filas, el tema define \(n)."
            }
        }
    }

    /// Calcula el color de cada tecla.
    public func colors() throws -> KeyColors {
        var result = AlloyFPSLayout.solid(try background.map(RGB.init(hex:)) ?? .off)

        if let gradient {
            let stops = try gradient.colors.map(RGB.init(hex:))
            if !stops.isEmpty {
                for key in AlloyFPSLayout.keys {
                    let t = gradient.position(of: key)
                    result[key.id] = gradient.smooth == false ? stops.step(at: t) : stops.interpolate(at: t)
                }
            }
        }

        if let rows {
            guard rows.count <= 6 else { throw ThemeError.tooManyRows(rows.count) }
            for (index, hex) in rows.enumerated() {
                guard let hex else { continue }
                let color = try RGB(hex: hex)
                for key in AlloyFPSLayout.keys where key.row == index { result[key.id] = color }
            }
        }

        for (zone, hex) in (zones ?? [:]).sorted(by: { $0.key < $1.key }) {
            guard let group = KeyGroup(rawValue: zone) else { throw ThemeError.unknownZone(zone) }
            let color = try RGB(hex: hex)
            for key in AlloyFPSLayout.keys(in: group) { result[key.id] = color }
        }

        for (name, hex) in keys ?? [:] {
            guard let offset = AlloyFPSLayout.keyNames[name.lowercased()] else { throw ThemeError.unknownKey(name) }
            result[offset] = try RGB(hex: hex)
        }
        return result
    }
}

extension Theme.Gradient {
    /// Posición de la tecla a lo largo del degradado, de 0 a 1.
    func position(of key: KeyDefinition) -> Double {
        let size = AlloyFPSLayout.size
        let x = Double(key.frame.midX / size.width)
        let y = Double(key.frame.midY / size.height)
        switch direction {
        case .horizontal: return x
        case .vertical: return y
        case .diagonal: return (x + y) / 2
        }
    }
}

extension Array where Element == RGB {
    func interpolate(at t: Double) -> RGB {
        guard count > 1 else { return self[0] }
        let scaled = Swift.max(0, Swift.min(1, t)) * Double(count - 1)
        let i = Swift.min(Int(scaled), count - 2)
        let f = scaled - Double(i)
        let a = self[i], b = self[i + 1]
        func mix(_ x: UInt8, _ y: UInt8) -> UInt8 { UInt8((Double(x) + (Double(y) - Double(x)) * f).rounded()) }
        return RGB(mix(a.r, b.r), mix(a.g, b.g), mix(a.b, b.b))
    }

    func step(at t: Double) -> RGB {
        self[Swift.min(count - 1, Int(Swift.max(0, t) * Double(count)))]
    }
}

extension RGB {
    /// Color en formato `#RRGGBB`.
    public init(hex: String) throws {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { throw Theme.ThemeError.invalidColor(hex) }
        self.init(UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF))
    }
}

extension KeyDefinition {
    /// Fila física: 0 = F1–F12, 5 = barra espaciadora. Las teclas altas cuentan en su fila superior.
    public var row: Int { Int(frame.minY) }
}

extension AlloyFPSLayout {
    /// Nombre de cada tecla (para los temas) → offset del LED.
    /// Las teclas de puntuación usan el nombre de su posición en la disposición estándar.
    public static let keyNames: [String: UInt8] = {
        var names: [UInt8: String] = [:]
        for (i, c) in "abcdefghijklmnopqrstuvwxyz".enumerated() { names[UInt8(0x04 + i)] = String(c) }
        for (i, c) in "1234567890".enumerated() { names[UInt8(0x1E + i)] = String(c) }
        for i in 0..<12 { names[UInt8(0x3A + i)] = "f\(i + 1)" }
        for i in 1...9 { names[UInt8(0x58 + i)] = "num\(i)" }
        let other: [UInt8: String] = [
            0x28: "enter", 0x29: "esc", 0x2A: "backspace", 0x2B: "tab", 0x2C: "space",
            0x2D: "minus", 0x2E: "equal", 0x2F: "lbracket", 0x30: "rbracket", 0x31: "backslash",
            0x32: "nonushash", 0x33: "semicolon", 0x34: "quote", 0x35: "grave", 0x36: "comma",
            0x37: "period", 0x38: "slash", 0x39: "caps", 0x46: "prtsc", 0x47: "scrlk", 0x48: "pause",
            0x49: "ins", 0x4A: "home", 0x4B: "pgup", 0x4C: "del", 0x4D: "end", 0x4E: "pgdn",
            0x4F: "right", 0x50: "left", 0x51: "down", 0x52: "up",
            0x53: "numlock", 0x54: "num/", 0x55: "num*", 0x56: "num-", 0x57: "num+", 0x58: "numenter",
            0x62: "num0", 0x63: "num.", 0x64: "nonusbackslash", 0x65: "menu",
            0xE0: "lctrl", 0xE1: "lshift", 0xE2: "lalt", 0xE3: "lwin",
            0xE4: "rctrl", 0xE5: "rshift", 0xE6: "altgr",
        ]
        names.merge(other) { $1 }

        var result: [String: UInt8] = ["fn": fnOffset]
        for key in keys {
            if let u = key.usage, let name = names[u] { result[name] = key.id }
        }
        return result
    }()
}
