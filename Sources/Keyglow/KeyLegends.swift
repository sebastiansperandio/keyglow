import Carbon.HIToolbox
import Foundation

/// Leyendas de las teclas según la distribución de teclado activa en macOS
/// (por ejemplo, "Ñ" en español en lugar de ";").
enum KeyLegends {
    /// Código HID → tecla virtual de macOS, solo para las teclas que escriben caracteres.
    private static let virtualKeys: [UInt8: Int] = [
        0x04: kVK_ANSI_A, 0x05: kVK_ANSI_B, 0x06: kVK_ANSI_C, 0x07: kVK_ANSI_D, 0x08: kVK_ANSI_E,
        0x09: kVK_ANSI_F, 0x0A: kVK_ANSI_G, 0x0B: kVK_ANSI_H, 0x0C: kVK_ANSI_I, 0x0D: kVK_ANSI_J,
        0x0E: kVK_ANSI_K, 0x0F: kVK_ANSI_L, 0x10: kVK_ANSI_M, 0x11: kVK_ANSI_N, 0x12: kVK_ANSI_O,
        0x13: kVK_ANSI_P, 0x14: kVK_ANSI_Q, 0x15: kVK_ANSI_R, 0x16: kVK_ANSI_S, 0x17: kVK_ANSI_T,
        0x18: kVK_ANSI_U, 0x19: kVK_ANSI_V, 0x1A: kVK_ANSI_W, 0x1B: kVK_ANSI_X, 0x1C: kVK_ANSI_Y,
        0x1D: kVK_ANSI_Z,
        0x1E: kVK_ANSI_1, 0x1F: kVK_ANSI_2, 0x20: kVK_ANSI_3, 0x21: kVK_ANSI_4, 0x22: kVK_ANSI_5,
        0x23: kVK_ANSI_6, 0x24: kVK_ANSI_7, 0x25: kVK_ANSI_8, 0x26: kVK_ANSI_9, 0x27: kVK_ANSI_0,
        0x2D: kVK_ANSI_Minus, 0x2E: kVK_ANSI_Equal, 0x2F: kVK_ANSI_LeftBracket, 0x30: kVK_ANSI_RightBracket,
        0x32: kVK_ANSI_Backslash, 0x33: kVK_ANSI_Semicolon, 0x34: kVK_ANSI_Quote,
        0x36: kVK_ANSI_Comma, 0x37: kVK_ANSI_Period, 0x38: kVK_ANSI_Slash,
        // En teclados ISO, macOS cruza estas dos teclas respecto del HID.
        0x35: kVK_ISO_Section, 0x64: kVK_ANSI_Grave,
    ]

    /// Tipo de teclado ISO genérico: el Alloy FPS RGB que calibramos es ISO.
    private static let isoKeyboardType: UInt32 = 41

    static func current() -> [UInt8: String] {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return [:] }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return [:] }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)

        var result: [UInt8: String] = [:]
        for (usage, vk) in virtualKeys {
            var deadKeys: UInt32 = 0
            var length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(layout, UInt16(vk), UInt16(kUCKeyActionDisplay), 0,
                                        isoKeyboardType, OptionBits(kUCKeyTranslateNoDeadKeysMask),
                                        &deadKeys, chars.count, &length, &chars)
            guard status == noErr, length > 0 else { continue }
            let s = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !s.isEmpty, !s.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { continue }
            result[usage] = s.uppercased()
        }
        return result
    }
}
