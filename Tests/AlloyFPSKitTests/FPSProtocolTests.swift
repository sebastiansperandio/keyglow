import Testing
@testable import AlloyFPSKit

@Suite struct FPSProtocolTests {
    @Test func selectProfileMatchesCapturedFormat() {
        let p = FPSProtocol.selectProfile(2)
        #expect(p.count == 264)
        #expect(Array(p[0..<8]) == [0x07, 0x01, 0x02, 0x00, 0x00, 0x00, 0x04, 0x01])
        #expect(p[8...].allSatisfy { $0 == 0 })
    }

    @Test func directFramePutsEachChannelAtTheLedOffset() {
        let frame = FPSProtocol.directFrame([0x1B: RGB(10, 20, 30)])  // A
        #expect(frame.count == 3)
        #expect(frame.map { Array($0[0..<4]) } == [[0x07, 0x16, 0x01, 0xA0], [0x07, 0x16, 0x02, 0xA0], [0x07, 0x16, 0x03, 0xA0]])
        #expect(frame.map { $0[0x1B] } == [10, 20, 30])
    }

    @Test func uniformStaticEffectLayout() {
        let p = FPSProtocol.staticEffect(profile: 1, base: RGB(0xFE, 0, 0), perKey: false)
        #expect(Array(p[0..<3]) == [0x07, 0x02, 0x01])
        #expect(p[0x09] == 0x01 && p[0x0A] == 0x02)
        #expect(p[0x0B] == 100)  // brillo por defecto
        #expect(p[0x1C...0x24].allSatisfy { $0 == 0xFF })
        #expect(p[0x25..<0x40].allSatisfy { $0 == 0xFE })
        #expect(p[0x40..<0x76].allSatisfy { $0 == 0x00 })
        #expect(p[0x0C..<0x1C].allSatisfy { $0 == 0x00 })
        #expect(Array(p[0x76..<0x7F]) == [0x05, 0x04, 0x09, 0x04, 0x04, 0x05, 0x05, 0x05, 0x09])
        #expect(p[0x7F...].allSatisfy { $0 == 0 })
    }

    @Test func perKeyEffectSetsFreestyleFlags() {
        let p = FPSProtocol.staticEffect(profile: 3, base: .white, perKey: true)
        #expect(p[0x7F...0x87].allSatisfy { $0 == 0x03 })
        #expect(p[0x88...].allSatisfy { $0 == 0 })
    }

    @Test func brightnessIsClampedPercentage() {
        #expect(FPSProtocol.staticEffect(profile: 1, base: .white, perKey: false, brightness: 40)[0x0B] == 40)
        #expect(FPSProtocol.staticEffect(profile: 1, base: .white, perKey: false, brightness: 250)[0x0B] == 100)
        #expect(FPSProtocol.staticEffect(profile: 1, base: .white, perKey: false, brightness: -5)[0x0B] == 0)
    }

    @Test func writeProfileSequence() {
        var colors = AlloyFPSLayout.solid(RGB(255, 0, 0))
        colors[0x08] = RGB(0, 255, 0)  // Esc
        let seq = FPSProtocol.writeProfile(2, colors: colors, brightness: 60)
        #expect(seq.map { [$0[1], $0[2], $0[3]] } == [
            [0x81, 0x02, 0x00], [0x01, 0x02, 0x00],
            [0x06, 0x02, 0x01], [0x06, 0x02, 0x02], [0x06, 0x02, 0x03], [0x06, 0x02, 0x04],
            [0x02, 0x02, 0x00], [0x02, 0x02, 0x00],
        ])
        #expect(seq[2][0x08] == 0 && seq[3][0x08] == 255)        // Esc verde
        #expect(seq[5][8] == 255 && seq[5][25] == 0)             // extendido = color base (rojo)
        #expect(seq[6][0x7F] == 0x03)                            // freestyle
        #expect(seq[6][0x0B] == 60)                              // brillo
    }

    @Test func layoutCoversEveryLedOnce() {
        let ids = AlloyFPSLayout.keys.map(\.id)
        #expect(ids.count == 105)
        #expect(Set(ids).count == 105)
        #expect(AlloyFPSLayout.keys(in: .wasd).count == 4)
        #expect(AlloyFPSLayout.keys(in: .symbols).count == 12)  // ISO: sin la \\ de ANSI
        #expect(AlloyFPSLayout.keys(in: .editing).count == 3)
    }

    @Test func everyKeyBelongsToAZone() {
        let orphans = AlloyFPSLayout.keys.filter { $0.groups.isEmpty }.map(\.label)
        #expect(orphans.isEmpty, "Teclas sin zona: \(orphans)")
    }

    @Test func ledCorrectionScalesBrightnessAndKeepsHue() {
        #expect(RGB(0, 255, 128).ledCorrected == RGB(0, 255, 128))   // a pleno brillo no cambia
        #expect(RGB(128, 128, 128).ledCorrected == RGB(56, 56, 56))   // gris medio → 22 % de luz
        #expect(RGB(1, 2, 3).ledCorrected == RGB(1, 1, 1))            // nunca apaga un canal encendido
        // Conserva el tono: el piso marrón sigue siendo marrón (verde/rojo ≈ 0,33), no rojo.
        let floor = RGB(0x8A, 0x2E, 0).ledCorrected
        #expect(abs(Double(floor.g) / Double(floor.r) - 46.0 / 138.0) < 0.03)
        // Los dos verdes del tubo y los marrones del piso de Mario deben quedar bien separados.
        #expect(RGB(0, 0xA0, 0).ledCorrected.g < RGB(0, 0xE0, 0).ledCorrected.g / 2)
        #expect(RGB(0x8A, 0x2E, 0).ledCorrected.r < RGB(0xE0, 0x5A, 0).ledCorrected.r / 2)
    }

    @Test func parsesProfileSwitchEvents() {
        #expect(FPSProtocol.parseProfileSwitch([0x09, 0x04, 0x04, 0x02, 0x01, 0x00, 0x14, 0x01, 0x00]) == 2)
        #expect(FPSProtocol.parseProfileSwitch([0x09, 0x04, 0x04, 0x03, 0x01, 0x00, 0x1E, 0x01, 0x00]) == 3)
        #expect(FPSProtocol.parseProfileSwitch([0x09, 0xF6, 0x01, 0x02, 0x00, 0x01, 0x00, 0x00, 0x00]) == nil)  // tecla
        #expect(FPSProtocol.parseProfileSwitch([0x09, 0x00, 0x00, 0x81, 0x00, 0x01, 0x00, 0x00, 0x00]) == nil)  // respuesta
    }

    @Test func parsesActiveProfile() {
        var r = [UInt8](repeating: 0, count: 264)
        r[0] = 0x07; r[1] = 0x81; r[2] = 0x03
        #expect(FPSProtocol.parseActiveProfile(r) == 3)
        r[1] = 0x16
        #expect(FPSProtocol.parseActiveProfile(r) == nil)
    }
}
