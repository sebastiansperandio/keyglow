import AlloyFPSKit
import AppKit

/// Temas incluidos en la app (carpeta `Themes/` del repo, copiada dentro del .app).
enum ThemeLibrary {
    struct Entry: Identifiable {
        let theme: Theme
        let colors: KeyColors
        var id: String { theme.id }
    }

    static let all: [Entry] = {
        guard let dir = directory,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return [] }
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { url -> Entry? in
                guard let data = try? Data(contentsOf: url),
                      let theme = try? JSONDecoder().decode(Theme.self, from: data),
                      let colors = try? theme.colors() else { return nil }
                return Entry(theme: theme, colors: colors)
            }
            .sorted { $0.theme.name.localizedStandardCompare($1.theme.name) == .orderedAscending }
    }()

    /// Temas agrupados por categoría, en un orden fijo.
    static var sections: [(title: String, entries: [Entry])] {
        let order = ["Juegos", "Películas y series", "Ambientes"]
        let grouped = Dictionary(grouping: all) { $0.theme.category ?? "Otros" }
        return grouped.keys
            .sorted { (order.firstIndex(of: $0) ?? 99, $0) < (order.firstIndex(of: $1) ?? 99, $1) }
            .map { ($0, grouped[$0]!) }
    }

    private static var directory: URL? {
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("Themes"),
           FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }
        // Con `swift run`, desde la raíz del repo.
        let local = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Themes")
        return FileManager.default.fileExists(atPath: local.path) ? local : nil
    }
}

/// Convierte una imagen en colores de teclas: cada tecla toma el color promedio
/// de la zona de la imagen que queda debajo de ella.
enum ImageSampler {
    static func colors(from url: URL) -> KeyColors? {
        guard let image = NSImage(contentsOf: url),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return colors(from: cg)
    }

    static func colors(from image: CGImage) -> KeyColors? {
        let pxPerUnit = 12.0
        let size = AlloyFPSLayout.size
        let w = Int(size.width * pxPerUnit), h = Int(size.height * pxPerUnit)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }

        // Escalar para cubrir todo el teclado (como "rellenar"), centrado.
        let scale = max(Double(w) / Double(image.width), Double(h) / Double(image.height))
        let dw = Double(image.width) * scale, dh = Double(image.height) * scale
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: (Double(w) - dw) / 2, y: (Double(h) - dh) / 2, width: dw, height: dh))
        guard let data = ctx.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: w * h * 4)

        var result: KeyColors = [:]
        for key in AlloyFPSLayout.keys {
            // Promedio dentro de la tecla, dejando un margen. El bitmap tiene el origen abajo.
            let r = key.frame.insetBy(dx: key.frame.width * 0.15, dy: key.frame.height * 0.15)
            let x0 = Int(r.minX * pxPerUnit), x1 = Int(r.maxX * pxPerUnit)
            let y0 = h - Int(r.maxY * pxPerUnit), y1 = h - Int(r.minY * pxPerUnit)
            var sum = (0, 0, 0), count = 0
            for y in max(0, y0)..<min(h, y1) {
                for x in max(0, x0)..<min(w, x1) {
                    let i = (y * w + x) * 4
                    sum.0 += Int(pixels[i]); sum.1 += Int(pixels[i + 1]); sum.2 += Int(pixels[i + 2])
                    count += 1
                }
            }
            guard count > 0 else { continue }
            result[key.id] = boosted(RGB(UInt8(sum.0 / count), UInt8(sum.1 / count), UInt8(sum.2 / count)))
        }
        return result
    }

    /// Los LEDs lucen mejor con colores intensos: realzamos un poco la saturación.
    private static func boosted(_ c: RGB) -> RGB {
        let ns = NSColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ns.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let out = NSColor(hue: h, saturation: min(1, s * 1.25), brightness: b, alpha: 1).usingColorSpace(.sRGB)!
        func v(_ x: CGFloat) -> UInt8 { UInt8(max(0, min(255, (x * 255).rounded()))) }
        return RGB(v(out.redComponent), v(out.greenComponent), v(out.blueComponent))
    }
}
