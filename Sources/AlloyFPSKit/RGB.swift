import Foundation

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

// MARK: - Corrección de color para LEDs

/// Las pantallas usan sRGB, una escala con curva gamma (≈2,2): un 160 se ve bastante
/// más oscuro que la mitad. Los LEDs, en cambio, emiten luz proporcional al valor, así
/// que sin corregir los tonos oscuros se ven casi tan fuertes como los claros (el piso
/// marrón de Mario y sus ladrillos naranjas salen iguales).
///
/// Medido con cámara sobre el teclado: aplicar la curva a cada canal por separado
/// arregla el brillo pero desplaza el tono (los naranjas se vuelven rojos, porque el
/// verde cae mucho más que el rojo). Lo que funciona es aplicar la curva solo a la
/// intensidad del color y conservar la proporción entre canales: el tono queda como
/// en la pantalla y el contraste de brillo también (ver `docs/PROTOCOL.md`).
private let ledGamma = 2.2

extension RGB {
    /// El color convertido para que en el teclado se vea como en la pantalla.
    public var ledCorrected: RGB {
        let peak = Double(max(r, g, b)) / 255
        guard peak > 0 else { return self }
        let factor = pow(peak, ledGamma - 1)
        // Un canal encendido nunca se apaga del todo.
        func scale(_ v: UInt8) -> UInt8 { v == 0 ? 0 : UInt8(max(1, (Double(v) * factor).rounded())) }
        return RGB(scale(r), scale(g), scale(b))
    }
}

extension Dictionary where Key == UInt8, Value == RGB {
    public var ledCorrected: KeyColors { mapValues(\.ledCorrected) }
}
