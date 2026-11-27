/// Color de un LED (0–255 por canal).
public struct RGB: Hashable, Codable, Sendable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8

    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    public static let off = RGB(0, 0, 0)
    public static let white = RGB(255, 255, 255)

    public var isOff: Bool { r == 0 && g == 0 && b == 0 }
}

/// Colores de todas las teclas, indexados por la posición del LED en el paquete.
public typealias KeyColors = [UInt8: RGB]

extension Dictionary where Key == UInt8, Value == RGB {
    /// Color más frecuente: lo usa el teclado como color base del perfil.
    public var dominantColor: RGB {
        var counts: [RGB: Int] = [:]
        for c in values { counts[c, default: 0] += 1 }
        return counts.max { $0.value < $1.value }?.key ?? .off
    }
}
