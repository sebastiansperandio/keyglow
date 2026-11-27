#!/usr/bin/env swift
// Genera Resources/AppIcon.icns: una tecla con luz RGB debajo.
// Uso: swift scripts/make-icon.swift
import AppKit
import CoreImage

let size: CGFloat = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!

func context() -> CGContext {
    CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
              space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func linear(_ ctx: CGContext, _ path: CGPath, _ top: CGColor, _ bottom: CGColor, _ rect: CGRect) {
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    let g = CGGradient(colorsSpace: cs, colors: [top, bottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])
    ctx.restoreGState()
}

let rainbow: [CGColor] = [0xFF2D55, 0xFF9500, 0xFFE600, 0x34E36A, 0x00D4FF, 0x3A5BFF, 0xB03AFF, 0xFF2D55].map { color($0) }

// Fondo: cuadrado redondeado de macOS (área útil de 824 px con margen de 100).
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Tecla
let cap = CGRect(x: 512 - 225, y: 512 - 205, width: 450, height: 450)
let capPath = CGPath(roundedRect: cap, cornerWidth: 70, cornerHeight: 70, transform: nil)
let face = cap.insetBy(dx: 58, dy: 0).offsetBy(dx: 0, dy: 0)
let faceRect = CGRect(x: face.minX, y: cap.minY + 92, width: face.width, height: cap.height - 92 - 36)
let facePath = CGPath(roundedRect: faceRect, cornerWidth: 46, cornerHeight: 46, transform: nil)

// 1. Halo RGB: gradiente cónico con la forma de la tecla, desenfocado.
let glowCtx = context()
glowCtx.addPath(CGPath(roundedRect: cap.insetBy(dx: -18, dy: -18), cornerWidth: 90, cornerHeight: 90, transform: nil))
glowCtx.clip()
// Degradado cónico dibujado como 360 porciones con los colores interpolados.
func components(_ hex: UInt32) -> (CGFloat, CGFloat, CGFloat) {
    let r = CGFloat((hex >> 16) & 0xFF) / 255
    let g = CGFloat((hex >> 8) & 0xFF) / 255
    let b = CGFloat(hex & 0xFF) / 255
    return (r, g, b)
}
let hexStops: [UInt32] = [0xFF2D55, 0xFF9500, 0xFFE600, 0x34E36A, 0x00D4FF, 0x3A5BFF, 0xB03AFF, 0xFF2D55]
let stops = hexStops.map(components)
let slices = 360
for i in 0..<slices {
    let t = CGFloat(i) / CGFloat(slices) * CGFloat(stops.count - 1)
    let k = min(Int(t), stops.count - 2), f = t - CGFloat(k)
    let (a, b) = (stops[k], stops[k + 1])
    glowCtx.setFillColor(CGColor(srgbRed: a.0 + (b.0 - a.0) * f, green: a.1 + (b.1 - a.1) * f,
                                 blue: a.2 + (b.2 - a.2) * f, alpha: 1))
    let a0 = CGFloat.pi / 2 + CGFloat(i) / CGFloat(slices) * 2 * .pi
    let a1 = CGFloat.pi / 2 + CGFloat(i + 1) / CGFloat(slices) * 2 * .pi + 0.01
    glowCtx.move(to: CGPoint(x: 512, y: 512))
    glowCtx.addArc(center: CGPoint(x: 512, y: 512), radius: 800, startAngle: a0, endAngle: a1, clockwise: false)
    glowCtx.closePath()
    glowCtx.fillPath()
}
let blurred = CIImage(cgImage: glowCtx.makeImage()!)
    .clampedToExtent()
    .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 70])
    .cropped(to: CGRect(x: 0, y: 0, width: size, height: size))
let glow = CIContext().createCGImage(blurred, from: blurred.extent)!

// 2. Composición
let ctx = context()
ctx.saveGState()
ctx.addPath(bodyPath); ctx.clip()
linear(ctx, bodyPath, color(0x2A2A31), color(0x0E0E11), body)
ctx.setAlpha(0.95)
ctx.draw(glow, in: CGRect(x: 0, y: 0, width: size, height: size))
ctx.setAlpha(1)

// Sombra y cuerpo de la tecla
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: color(0x000000, 0.55))
ctx.addPath(capPath); ctx.setFillColor(color(0x18181C)); ctx.fillPath()
ctx.restoreGState()
linear(ctx, capPath, color(0x34343B), color(0x141417), cap)

// Cara superior
linear(ctx, facePath, color(0x404048), color(0x26262C), faceRect)
ctx.addPath(facePath); ctx.setStrokeColor(color(0xFFFFFF, 0.10)); ctx.setLineWidth(3); ctx.strokePath()

// Leyenda luminosa: una línea con los colores del arcoíris.
let legend = CGRect(x: 512 - 95, y: faceRect.midY - 13, width: 190, height: 26)
let legendPath = CGPath(roundedRect: legend, cornerWidth: 13, cornerHeight: 13, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 30, color: color(0x8FD8FF, 0.9))
ctx.addPath(legendPath); ctx.setFillColor(color(0xFFFFFF)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(legendPath); ctx.clip()
ctx.drawLinearGradient(CGGradient(colorsSpace: cs, colors: rainbow as CFArray, locations: nil)!,
                       start: CGPoint(x: legend.minX, y: 0), end: CGPoint(x: legend.maxX, y: 0), options: [])
ctx.restoreGState()

// Borde sutil del ícono
ctx.restoreGState()
ctx.addPath(bodyPath); ctx.setStrokeColor(color(0xFFFFFF, 0.08)); ctx.setLineWidth(2); ctx.strokePath()

// 3. Exportar iconset → icns
let master = ctx.makeImage()!
let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)

func writePNG(_ px: Int, _ name: String) {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(master, in: CGRect(x: 0, y: 0, width: px, height: px))
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
}
for s in [16, 32, 128, 256, 512] {
    writePNG(s, "icon_\(s)x\(s).png")
    writePNG(s * 2, "icon_\(s)x\(s)@2x.png")
}
try! NSBitmapImageRep(cgImage: master).representation(using: .png, properties: [:])!
    .write(to: URL(fileURLWithPath: "docs/images/icon.png"))

let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try! p.run(); p.waitUntilExit()
print(p.terminationStatus == 0 ? "✓ Resources/AppIcon.icns" : "✗ iconutil falló")
