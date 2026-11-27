import Foundation
import Testing
@testable import AlloyFPSKit

@Suite struct ThemeTests {
    static let themesDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Themes")

    static var themeFiles: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: themesDirectory, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
    }

    @Test func repositoryHasThemes() {
        #expect(Self.themeFiles.count >= 10)
    }

    @Test(arguments: themeFiles)
    func everyThemeIsValid(_ file: URL) throws {
        let theme = try JSONDecoder().decode(Theme.self, from: Data(contentsOf: file))
        let colors = try theme.colors()
        #expect(colors.count == AlloyFPSLayout.keys.count)
        #expect(!theme.name.isEmpty && !theme.description.isEmpty)
    }

    @Test func themeNamesAreUnique() throws {
        let names = try Self.themeFiles.map { try JSONDecoder().decode(Theme.self, from: Data(contentsOf: $0)).name }
        #expect(Set(names).count == names.count)
    }

    @Test func layersApplyInOrder() throws {
        let json = """
        {
          "name": "Prueba", "description": "x",
          "background": "#010101",
          "rows": [null, "#020202"],
          "zones": { "wasd": "#030303" },
          "keys": { "w": "#040404", "fn": "#050505" }
        }
        """
        let colors = try JSONDecoder().decode(Theme.self, from: Data(json.utf8)).colors()
        let names = AlloyFPSLayout.keyNames
        #expect(colors[names["esc"]!] == RGB(1, 1, 1))     // fondo
        #expect(colors[names["1"]!] == RGB(2, 2, 2))       // fila 1
        #expect(colors[names["a"]!] == RGB(3, 3, 3))       // zona
        #expect(colors[names["w"]!] == RGB(4, 4, 4))       // la tecla gana a la zona
        #expect(colors[names["fn"]!] == RGB(5, 5, 5))
    }

    @Test func horizontalGradientGoesLeftToRight() throws {
        let theme = Theme(name: "g", description: "g", category: nil, background: nil,
                          gradient: .init(direction: .horizontal, colors: ["#FF0000", "#0000FF"], smooth: nil),
                          rows: nil, zones: nil, keys: nil)
        let colors = try theme.colors()
        let names = AlloyFPSLayout.keyNames
        let left = colors[names["esc"]!]!, right = colors[names["num-"]!]!
        #expect(left.r > left.b && right.b > right.r)
    }

    @Test func invalidInputIsReported() {
        func decode(_ s: String) throws -> KeyColors {
            try JSONDecoder().decode(Theme.self, from: Data(s.utf8)).colors()
        }
        #expect(throws: Theme.ThemeError.unknownKey("teclaRara")) {
            try decode(##"{"name":"x","description":"x","keys":{"teclaRara":"#FFFFFF"}}"##)
        }
        #expect(throws: Theme.ThemeError.invalidColor("rojo")) {
            try decode(##"{"name":"x","description":"x","background":"rojo"}"##)
        }
        #expect(throws: Theme.ThemeError.unknownZone("pies")) {
            try decode(##"{"name":"x","description":"x","zones":{"pies":"#FFFFFF"}}"##)
        }
    }

    @Test func everyKeyHasAName() {
        #expect(AlloyFPSLayout.keyNames.count == AlloyFPSLayout.keys.count)
    }
}
