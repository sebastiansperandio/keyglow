import CoreGraphics

/// Una tecla física: dónde está, qué LED la ilumina y qué código HID envía.
public struct KeyDefinition: Identifiable, Hashable, Sendable {
    /// Posición del LED en el paquete de color (identificador único).
    public let id: UInt8
    /// Código HID (página 0x07). `nil` para Fn, que no envía nada al sistema.
    public let usage: UInt8?
    /// Leyenda de respaldo, independiente de la distribución del sistema.
    public let label: String
    /// Rectángulo en unidades de tecla (1u = una tecla estándar).
    public let frame: CGRect
    public let shape: Shape
    public let groups: Set<KeyGroup>

    public enum Shape: Sendable { case rect, isoEnter }

    public var ledOffset: UInt8 { id }
}

public enum KeyGroup: String, CaseIterable, Identifiable, Sendable {
    case letters, numbers, symbols, editing, wasd, function, modifiers, navigation, arrows, numpad
    public var id: String { rawValue }
}

/// Distribución ISO del HyperX Alloy FPS RGB (105 teclas).
///
/// Las posiciones de los LEDs salen de `calibration/fps-rgb-leds.json`,
/// generado con `tools/calibrate.swift`.
public enum AlloyFPSLayout {
    public static let size = CGSize(width: 22.5, height: 6.25)

    /// Offset del LED de Fn, la única tecla sin código HID.
    static let fnOffset: UInt8 = 0x8D

    /// Código HID → offset del LED (calibrado).
    static let ledOffsets: [UInt8: UInt8] = [
        0x04: 0x1B, 0x05: 0x6C, 0x06: 0x4C, 0x07: 0x3B, 0x08: 0x3A, 0x09: 0x4B, 0x0A: 0x5B, 0x0B: 0x6B,
        0x0C: 0x8A, 0x0D: 0x7B, 0x0E: 0x8B, 0x0F: 0x13, 0x10: 0x8C, 0x11: 0x7C, 0x12: 0x12, 0x13: 0x22,
        0x14: 0x1A, 0x15: 0x4A, 0x16: 0x2B, 0x17: 0x5A, 0x18: 0x7A, 0x19: 0x5C, 0x1A: 0x2A, 0x1B: 0x3C,
        0x1C: 0x6A, 0x1D: 0x2C, 0x1E: 0x19, 0x1F: 0x29, 0x20: 0x39, 0x21: 0x49, 0x22: 0x59, 0x23: 0x69,
        0x24: 0x79, 0x25: 0x89, 0x26: 0x11, 0x27: 0x21, 0x28: 0x26, 0x29: 0x08, 0x2A: 0x2F, 0x2B: 0x0A,
        0x2C: 0x4D, 0x2D: 0x31, 0x2E: 0x0F, 0x2F: 0x32, 0x30: 0x7E, 0x32: 0x16, 0x33: 0x23, 0x34: 0x33,
        0x35: 0x09, 0x36: 0x14, 0x37: 0x24, 0x38: 0x34, 0x39: 0x0B, 0x3A: 0x18, 0x3B: 0x28, 0x3C: 0x38,
        0x3D: 0x48, 0x3E: 0x58, 0x3F: 0x68, 0x40: 0x78, 0x41: 0x88, 0x42: 0x10, 0x43: 0x20, 0x44: 0x30,
        0x45: 0x0E, 0x46: 0x1E, 0x47: 0x2E, 0x48: 0x3E, 0x49: 0x4E, 0x4A: 0x5E, 0x4B: 0x6E, 0x4C: 0x3F,
        0x4D: 0x4F, 0x4E: 0x5F, 0x4F: 0x37, 0x50: 0x17, 0x51: 0x27, 0x52: 0x8F, 0x53: 0x44, 0x54: 0x54,
        0x55: 0x64, 0x56: 0x74, 0x57: 0x84, 0x58: 0x94, 0x59: 0x55, 0x5A: 0x65, 0x5B: 0x75, 0x5C: 0x81,
        0x5D: 0x91, 0x5E: 0x45, 0x5F: 0x41, 0x60: 0x51, 0x61: 0x61, 0x62: 0x85, 0x63: 0x95, 0x64: 0x1C,
        0x65: 0x15, 0xE0: 0x0D, 0xE1: 0x0C, 0xE2: 0x2D, 0xE3: 0x1D, 0xE4: 0x7F, 0xE5: 0x6F, 0xE6: 0x7D,
    ]

    public static let keys: [KeyDefinition] = {
        var keys: [KeyDefinition] = []
        func add(_ usage: UInt8?, _ label: String, _ x: CGFloat, _ y: CGFloat,
                 w: CGFloat = 1, h: CGFloat = 1, shape: KeyDefinition.Shape = .rect) {
            let offset = usage.flatMap { ledOffsets[$0] } ?? fnOffset
            keys.append(KeyDefinition(id: offset, usage: usage, label: label,
                                      frame: CGRect(x: x, y: y, width: w, height: h),
                                      shape: shape, groups: groups(for: usage)))
        }

        // Fila de funciones
        add(0x29, "esc", 0, 0)
        for i in 0..<4 { add(UInt8(0x3A + i), "F\(i + 1)", 2 + CGFloat(i), 0) }
        for i in 0..<4 { add(UInt8(0x3E + i), "F\(i + 5)", 6.5 + CGFloat(i), 0) }
        for i in 0..<4 { add(UInt8(0x42 + i), "F\(i + 9)", 11 + CGFloat(i), 0) }
        add(0x46, "prt sc", 15.25, 0); add(0x47, "scr lk", 16.25, 0); add(0x48, "pause", 17.25, 0)

        // Números
        var y: CGFloat = 1.25
        add(0x35, "`", 0, y)
        for (i, l) in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"].enumerated() {
            add(UInt8(0x1E + i), l, 1 + CGFloat(i), y)
        }
        add(0x2D, "-", 11, y); add(0x2E, "=", 12, y); add(0x2A, "⌫", 13, y, w: 2)
        add(0x49, "ins", 15.25, y); add(0x4A, "home", 16.25, y); add(0x4B, "pg up", 17.25, y)
        add(0x53, "num", 18.5, y); add(0x54, "/", 19.5, y); add(0x55, "*", 20.5, y); add(0x56, "-", 21.5, y)

        // QWERTY
        y = 2.25
        add(0x2B, "tab", 0, y, w: 1.5)
        for (i, u) in [0x14, 0x1A, 0x08, 0x15, 0x17, 0x1C, 0x18, 0x0C, 0x12, 0x13].enumerated() {
            add(UInt8(u), letter(UInt8(u)), 1.5 + CGFloat(i), y)
        }
        add(0x2F, "[", 11.5, y); add(0x30, "]", 12.5, y)
        add(0x28, "⏎", 13.5, y, w: 1.5, h: 2, shape: .isoEnter)
        add(0x4C, "del", 15.25, y); add(0x4D, "end", 16.25, y); add(0x4E, "pg dn", 17.25, y)
        add(0x5F, "7", 18.5, y); add(0x60, "8", 19.5, y); add(0x61, "9", 20.5, y)
        add(0x57, "+", 21.5, y, h: 2)

        // ASDF
        y = 3.25
        add(0x39, "caps", 0, y, w: 1.75)
        for (i, u) in [0x04, 0x16, 0x07, 0x09, 0x0A, 0x0B, 0x0D, 0x0E, 0x0F].enumerated() {
            add(UInt8(u), letter(UInt8(u)), 1.75 + CGFloat(i), y)
        }
        add(0x33, ";", 10.75, y); add(0x34, "'", 11.75, y); add(0x32, "#", 12.75, y)
        add(0x5C, "4", 18.5, y); add(0x5D, "5", 19.5, y); add(0x5E, "6", 20.5, y)

        // ZXCV
        y = 4.25
        add(0xE1, "shift", 0, y, w: 1.25)
        add(0x64, "<", 1.25, y)
        for (i, u) in [0x1D, 0x1B, 0x06, 0x19, 0x05, 0x11, 0x10].enumerated() {
            add(UInt8(u), letter(UInt8(u)), 2.25 + CGFloat(i), y)
        }
        add(0x36, ",", 9.25, y); add(0x37, ".", 10.25, y); add(0x38, "/", 11.25, y)
        add(0xE5, "shift", 12.25, y, w: 2.75)
        add(0x52, "↑", 16.25, y)
        add(0x59, "1", 18.5, y); add(0x5A, "2", 19.5, y); add(0x5B, "3", 20.5, y)
        add(0x58, "⏎", 21.5, y, h: 2)

        // Fila inferior
        y = 5.25
        add(0xE0, "ctrl", 0, y, w: 1.25); add(0xE3, "win", 1.25, y, w: 1.25); add(0xE2, "alt", 2.5, y, w: 1.25)
        add(0x2C, "", 3.75, y, w: 6.25)
        add(0xE6, "alt gr", 10, y, w: 1.25); add(nil, "fn", 11.25, y, w: 1.25)
        add(0x65, "menu", 12.5, y, w: 1.25); add(0xE4, "ctrl", 13.75, y, w: 1.25)
        add(0x50, "←", 15.25, y); add(0x51, "↓", 16.25, y); add(0x4F, "→", 17.25, y)
        add(0x62, "0", 18.5, y, w: 2); add(0x63, ".", 20.5, y)

        return keys
    }()

    public static func keys(in group: KeyGroup) -> [KeyDefinition] {
        keys.filter { $0.groups.contains(group) }
    }

    /// Todas las teclas con el mismo color.
    public static func solid(_ color: RGB) -> KeyColors {
        Dictionary(uniqueKeysWithValues: keys.map { ($0.id, color) })
    }

    // MARK: - Privado

    static func letter(_ usage: UInt8) -> String {
        String(UnicodeScalar(UInt8(ascii: "A") + usage - 0x04))
    }

    /// Teclas de puntuación del bloque principal (incluida la tecla ISO junto a Shift).
    public static let symbolUsages: Set<UInt8> = [
        0x2D, 0x2E, 0x2F, 0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x64,
    ]

    static func groups(for usage: UInt8?) -> Set<KeyGroup> {
        guard let u = usage else { return [.modifiers] }  // Fn
        var g: Set<KeyGroup> = []
        if (0x04...0x1D).contains(u) { g.insert(.letters) }
        if (0x1E...0x27).contains(u) { g.insert(.numbers) }
        // Puntuación en la disposición estándar. Según el idioma, algunas son letras
        // (Ñ, Ç, Ü…): la app las reubica con la distribución activa (ver `symbolUsages`).
        if symbolUsages.contains(u) { g.insert(.symbols) }
        if [0x28, 0x2A, 0x2C].contains(u) { g.insert(.editing) }  // Enter, Backspace, Espacio
        if [0x1A, 0x04, 0x16, 0x07].contains(u) { g.insert(.wasd) }
        if (0x3A...0x45).contains(u) { g.insert(.function) }
        if (0xE0...0xE7).contains(u) || [0x29, 0x2B, 0x39, 0x65].contains(u) { g.insert(.modifiers) }
        if (0x46...0x4E).contains(u) { g.insert(.navigation) }
        if (0x4F...0x52).contains(u) { g.insert(.arrows) }
        if (0x53...0x63).contains(u) { g.insert(.numpad) }
        return g
    }
}
