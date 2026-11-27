/// Construcción de los paquetes del HyperX Alloy FPS RGB.
///
/// Todo es puro (sin E/S) para poder testearlo. Detalles en `docs/PROTOCOL.md`.
/// Cada paquete es un feature report de 264 bytes con report ID 0x07.
public enum FPSProtocol {
    public static let vendorID = 0x0951
    public static let productID = 0x16DC
    public static let reportID: UInt8 = 0x07
    public static let reportLength = 264

    public enum Command: UInt8 {
        case selectProfile = 0x01
        case setEffect = 0x02
        case setColor = 0x06
        case direct = 0x16
        case query = 0x81
    }

    public enum Channel: UInt8 {
        case red = 0x01, green = 0x02, blue = 0x03, extended = 0x04
    }

    /// Perfiles guardados en el teclado (Fn+F1, Fn+F2, Fn+F3).
    public static let profiles: ClosedRange<Int> = 1...3

    // MARK: - Paquetes

    static func packet(_ command: Command, _ b2: UInt8 = 0, _ b3: UInt8 = 0) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: reportLength)
        p[0] = reportID
        p[1] = command.rawValue
        p[2] = b2
        p[3] = b3
        return p
    }

    /// Consulta de estado. El feature report siguiente devuelve `07 81 <perfil activo> …`.
    public static func query(profile: Int = 1) -> [UInt8] {
        packet(.query, UInt8(profile))
    }

    /// Activa un perfil guardado. También saca al teclado del modo directo.
    public static func selectProfile(_ profile: Int) -> [UInt8] {
        var p = packet(.selectProfile, UInt8(profile))
        p[6] = 0x04
        p[7] = 0x01
        return p
    }

    /// Modo directo: muestra colores al instante, sin guardarlos.
    public static func directFrame(_ colors: KeyColors) -> [[UInt8]] {
        channelPackets(colors) { channel in packet(.direct, channel.rawValue, 0xA0) }
    }

    /// Colores por tecla del perfil activo (4 paquetes, incluido el extendido).
    public static func profileColors(_ colors: KeyColors) -> [[UInt8]] {
        var packets = channelPackets(colors) { channel in packet(.setColor, 0x02, channel.rawValue) }
        var ext = packet(.setColor, 0x02, Channel.extended.rawValue)
        let base = colors.dominantColor
        for o in extendedRed { ext[o] = base.r }
        for o in extendedGreen { ext[o] = base.g }
        for o in extendedBlue { ext[o] = base.b }
        packets.append(ext)
        return packets
    }

    /// Efecto estático. Con `perKey` el teclado usa el color de cada tecla ("freestyle");
    /// sin él, todo el perfil toma `base`. `brightness` va de 0 a 100 y queda guardado
    /// en el perfil: si se manda en 0, el teclado se apaga.
    public static func staticEffect(profile: Int, base: RGB, perKey: Bool, brightness: Int = 100) -> [UInt8] {
        var p = packet(.setEffect, UInt8(profile))
        p[0x09] = 0x01
        p[0x0A] = EffectMode.staticColor.rawValue
        p[0x0B] = UInt8(clamping: max(0, min(100, brightness)))
        for i in 0x1C...0x24 { p[i] = 0xFF }
        for i in 0x25..<0x40 { p[i] = base.r }
        for i in 0x40..<0x5B { p[i] = base.g }
        for i in 0x5B..<0x76 { p[i] = base.b }
        let tail: [UInt8] = [0x05, 0x04, 0x09, 0x04, 0x04, 0x05, 0x05, 0x05, 0x09]
        p.replaceSubrange(0x76..<0x7F, with: tail)
        if perKey {
            for i in 0x7F...0x87 { p[i] = 0x03 }
        }
        return p
    }

    /// Secuencia completa para guardar un perfil con colores por tecla.
    public static func writeProfile(_ profile: Int, colors: KeyColors, brightness: Int = 100) -> [[UInt8]] {
        let distinct = Set(colors.values).count
        let effect = staticEffect(profile: profile, base: colors.dominantColor, perKey: distinct > 1,
                                  brightness: brightness)
        return [query(profile: profile), selectProfile(profile)]
            + profileColors(colors)
            + [effect, effect]  // NGENUITY lo envía dos veces
    }

    // MARK: - Detalles

    public enum EffectMode: UInt8 {
        case wave = 0x00, colorCycle = 0x01, staticColor = 0x02, breathing = 0x03
    }

    static func channelPackets(_ colors: KeyColors, header: (Channel) -> [UInt8]) -> [[UInt8]] {
        [Channel.red, .green, .blue].map { channel in
            var p = header(channel)
            for (offset, c) in colors {
                let o = Int(offset)
                guard o >= 8, o < reportLength else { continue }
                switch channel {
                case .red: p[o] = c.r
                case .green: p[o] = c.g
                case .blue: p[o] = c.b
                case .extended: break
                }
            }
            return p
        }
    }

    static let extendedRed = [8, 9, 10, 11, 12, 13, 14, 15, 18, 19, 72, 79, 136, 137, 138, 139, 140, 141, 142, 143, 146, 147]
    static let extendedGreen = [25, 26, 27, 28, 29, 30, 31, 34, 35, 40, 41, 110, 111, 120, 121, 122, 123, 124, 125, 126, 130, 131]
    static let extendedBlue = [42, 43, 44, 45, 46, 47, 50, 51, 56, 57, 58, 93, 94, 95, 104, 105, 106, 107, 108, 109, 114, 115]

    /// Aviso que manda el teclado (input report) cuando se cambia de perfil con Fn+F1…F3:
    /// `09 04 04 <perfil> …`. Devuelve el perfil nuevo.
    public static func parseProfileSwitch(_ report: [UInt8]) -> Int? {
        guard report.count >= 4, report[0] == 0x09, report[1] == 0x04, report[2] == 0x04,
              profiles.contains(Int(report[3])) else { return nil }
        return Int(report[3])
    }

    /// Interpreta el feature report devuelto tras `query`.
    public static func parseActiveProfile(_ report: [UInt8]) -> Int? {
        guard report.count > 2, report[0] == reportID, report[1] == Command.query.rawValue else { return nil }
        return Int(report[2])
    }
}
