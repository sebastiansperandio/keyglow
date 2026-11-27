#!/usr/bin/env swift
// Calibración de LEDs del HyperX Alloy FPS RGB.
//
// Enciende una posición del paquete de color por vez (modo directo) y registra
// qué tecla física se iluminó leyendo la pulsación por HID. El resultado
// (posición en el paquete -> código HID de la tecla) se guarda en
// calibration/fps-rgb-leds.json. Si se interrumpe, al volver a correrlo continúa
// donde quedó.
//
// Uso:
//   swift tools/calibrate.swift           # calibrar (o continuar)
//   swift tools/calibrate.swift --reset   # empezar de cero
//   swift tools/calibrate.swift --check   # solo verifica la conexión, no cambia luces

import Foundation
import IOKit.hid

// MARK: - Configuración

let vendorID = 0x0951
let productID = 0x16DC
let reportID: UInt8 = 0x07
let reportLen = 264
let outputPath = "calibration/fps-rgb-leds.json"

/// Posiciones del paquete principal a recorrer (0x08 es el primer byte de datos).
let mainOffsets = Array(0x08...0xA7)
/// Posiciones del canal rojo del paquete "extendido" (canal 0x04), según la captura de NGENUITY.
let extOffsets = [8, 9, 10, 11, 12, 13, 14, 15, 18, 19, 72, 79, 136, 137, 138, 139, 140, 141, 142, 143, 146, 147]

let doubleTapWindow = 0.4
let duplicateWindow = 0.06

// MARK: - Nombres de teclas (HID usage page 0x07)

let keyNames: [Int: String] = {
    var n: [Int: String] = [:]
    for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { n[0x04 + i] = String(c) }
    for (i, c) in "1234567890".enumerated() { n[0x1E + i] = String(c) }
    for i in 0..<12 { n[0x3A + i] = "F\(i + 1)" }
    let rest: [Int: String] = [
        0x28: "Enter", 0x29: "Esc", 0x2A: "Backspace", 0x2B: "Tab", 0x2C: "Espacio",
        0x2D: "- (Minus)", 0x2E: "= (Equal)", 0x2F: "[ (LeftBracket)", 0x30: "] (RightBracket)",
        0x31: "\\ (Backslash)", 0x32: "# (NonUS Hash)", 0x33: "; (Semicolon)", 0x34: "' (Quote)",
        0x35: "` (Grave)", 0x36: ", (Comma)", 0x37: ". (Period)", 0x38: "/ (Slash)", 0x39: "Caps Lock",
        0x46: "Print Screen", 0x47: "Scroll Lock", 0x48: "Pause", 0x49: "Insert", 0x4A: "Home",
        0x4B: "Page Up", 0x4C: "Delete", 0x4D: "End", 0x4E: "Page Down",
        0x4F: "→", 0x50: "←", 0x51: "↓", 0x52: "↑",
        0x53: "Num Lock", 0x54: "Num /", 0x55: "Num *", 0x56: "Num -", 0x57: "Num +", 0x58: "Num Enter",
        0x59: "Num 1", 0x5A: "Num 2", 0x5B: "Num 3", 0x5C: "Num 4", 0x5D: "Num 5",
        0x5E: "Num 6", 0x5F: "Num 7", 0x60: "Num 8", 0x61: "Num 9", 0x62: "Num 0", 0x63: "Num .",
        0x64: "< > (NonUS Backslash)", 0x65: "Menu (Application)",
        0x87: "International1", 0x88: "International2", 0x89: "International3",
        0xE0: "Ctrl izq", 0xE1: "Shift izq", 0xE2: "Alt izq", 0xE3: "Win izq",
        0xE4: "Ctrl der", 0xE5: "Shift der", 0xE6: "Alt der / AltGr", 0xE7: "Win der",
    ]
    n.merge(rest) { $1 }
    return n
}()

func keyName(_ usage: Int) -> String { keyNames[usage] ?? String(format: "HID 0x%02X", usage) }

let usageSpace = 0x2C, usageEscape = 0x29, usageBackspace = 0x2A

// MARK: - Terminal

var originalTermios = termios()
let stdinIsTTY = isatty(STDIN_FILENO) == 1

func enterQuietTerminal() {
    guard stdinIsTTY else { return }
    tcgetattr(STDIN_FILENO, &originalTermios)
    var raw = originalTermios
    raw.c_lflag &= ~tcflag_t(ECHO | ICANON)
    tcsetattr(STDIN_FILENO, TCSANOW, &raw)
}

func restoreTerminal() {
    guard stdinIsTTY else { return }
    tcflush(STDIN_FILENO, TCIFLUSH)
    tcsetattr(STDIN_FILENO, TCSANOW, &originalTermios)
}

func say(_ s: String) { print(s); fflush(stdout) }

// MARK: - Dispositivo

final class Keyboard {
    let manager: IOHIDManager
    let control: IOHIDDevice

    init?(needsInput: Bool) {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let match: [String: Any] = [kIOHIDVendorIDKey: vendorID, kIOHIDProductIDKey: productID]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        guard let devs = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>,
              let ctrl = devs.first(where: {
                  (IOHIDDeviceGetProperty($0, kIOHIDMaxFeatureReportSizeKey as CFString) as? Int ?? 0) >= reportLen
              })
        else {
            say("No encontré el teclado. ¿Está conectado?")
            return nil
        }
        let rc = IOHIDDeviceOpen(ctrl, IOOptionBits(kIOHIDOptionsTypeNone))
        guard rc == kIOReturnSuccess else {
            say(String(format: "No pude abrir la interfaz de control (IOReturn 0x%08X).", rc))
            say("¿OpenRGB está abierto? Ciérralo con Cmd+Q.")
            return nil
        }
        control = ctrl

        guard needsInput else { return }
        let ri = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if ri == kIOReturnExclusiveAccess {
            say("Otro programa tiene tomado el teclado en exclusiva y no puedo leer qué tecla presionas.")
            say("Cierra Karabiner-Elements temporalmente (menú de Karabiner → Quit) y vuelve a correr el script.")
            return nil
        } else if ri != kIOReturnSuccess {
            say(String(format: "No pude leer el teclado (IOReturn 0x%08X).", ri))
            say("Revisa que la terminal tenga permiso de 'Monitorización de entrada'.")
            return nil
        }
    }

    @discardableResult
    func send(_ buf: [UInt8]) -> Bool {
        var b = buf
        let r = IOHIDDeviceSetReport(control, kIOHIDReportTypeFeature, CFIndex(b[0]), &b, b.count)
        if r != kIOReturnSuccess { say(String(format: "⚠️  SetReport falló: 0x%08X", r)) }
        return r == kIOReturnSuccess
    }

    func getFeature() -> [UInt8]? {
        var out = [UInt8](repeating: 0, count: reportLen)
        var len = CFIndex(reportLen)
        let r = IOHIDDeviceGetReport(control, kIOHIDReportTypeFeature, CFIndex(reportID), &out, &len)
        return r == kIOReturnSuccess ? Array(out.prefix(len)) : nil
    }

    static func packet(_ cmd: UInt8, _ b2: UInt8 = 0, _ b3: UInt8 = 0) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: reportLen)
        b[0] = reportID; b[1] = cmd; b[2] = b2; b[3] = b3
        return b
    }

    func activeProfile() -> Int? {
        send(Self.packet(0x81, 0x01))
        usleep(100_000)
        guard let fr = getFeature(), fr.count > 2, fr[1] == 0x81 else { return nil }
        return Int(fr[2])
    }

    func selectProfile(_ p: Int) {
        send(Self.packet(0x81, UInt8(p)))
        usleep(100_000)
        var b = Self.packet(0x01, UInt8(p))
        b[6] = 0x04; b[7] = 0x01
        send(b)
    }

    /// Modo directo: canales 1-3 (R, G, B) y opcionalmente el 4 (extendido).
    func sendDirect(r: [Int], g: [Int], b: [Int], ext: [Int]?) {
        for (ch, offs) in [(UInt8(1), r), (2, g), (3, b)] {
            var p = Self.packet(0x16, ch, 0xA0)
            for o in offs { p[o] = 0xFF }
            send(p)
            usleep(10_000)
        }
        if let ext {
            var p = Self.packet(0x16, 0x04, 0xA0)
            for o in ext { p[o] = 0xFF }
            send(p)
        }
    }
}

// MARK: - Datos

struct Entry: Codable {
    var packet: String      // "main" o "ext"
    var offset: Int
    var result: String      // "key", "none" (no se encendió nada), "nohid" (se encendió una tecla sin código HID, ej. Fn)
    var usage: Int?
    var key: String?
}

struct Output: Codable {
    var device = "HyperX Alloy FPS RGB (0951:16DC)"
    var method = "Modo directo, una posición por vez; tecla identificada por su código HID"
    var entries: [Entry] = []
}

struct Step { let packet: String; let offset: Int }

// MARK: - Calibración

final class Calibrator {
    static var shared: Calibrator!

    let kb: Keyboard
    let steps: [Step]
    var out: Output
    var index: Int
    var started = false
    var restoreProfile: Int?
    var currentFrame: (() -> Void)?

    var pending: (usage: Int, t: Double)?
    var pendingWork: DispatchWorkItem?
    var lastRaw: (usage: Int, t: Double)?

    init(kb: Keyboard, reset: Bool) {
        self.kb = kb
        steps = mainOffsets.map { Step(packet: "main", offset: $0) } + extOffsets.map { Step(packet: "ext", offset: $0) }
        if !reset, let data = FileManager.default.contents(atPath: outputPath),
           let saved = try? JSONDecoder().decode(Output.self, from: data) {
            out = saved
        } else {
            out = Output()
        }
        index = out.entries.count
    }

    func begin() {
        restoreProfile = kb.activeProfile()
        say("""

        ── Calibración de LEDs · HyperX Alloy FPS RGB ──────────────────────
        Se va a encender UNA tecla por vez. Presiona la tecla iluminada.

          • Espacio ×2 (rápido)  → no se encendió nada
          • Esc ×2               → se encendió una tecla que no responde (ej. Fn)
          • Backspace ×2         → deshacer el último paso
          • Ctrl+C               → salir (el progreso queda guardado)

        Si no se ve nada, sube el brillo con Fn + ↑.
        """)
        if index > 0 && index < steps.count {
            say("↻ Continuando desde el paso \(index + 1)/\(steps.count).")
        }
        if index >= steps.count { say("La calibración ya estaba completa. Usa --reset para repetirla."); finish(); return }
        // Prueba inicial: todo encendido.
        let all = mainOffsets
        currentFrame = { [kb] in kb.sendDirect(r: all, g: all, b: all, ext: nil) }
        currentFrame?()
        say("\nPrueba: el teclado debería estar TODO BLANCO. Presiona Espacio para empezar.")
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.currentFrame?() }
    }

    // Entrada de teclas (viene del callback de IOHIDManager).
    func keyDown(_ usage: Int) {
        let now = CFAbsoluteTimeGetCurrent()
        if let l = lastRaw, now - l.t < duplicateWindow { return }  // misma pulsación reportada por otra interfaz
        lastRaw = (usage, now)

        if let p = pending, p.usage == usage, now - p.t < doubleTapWindow {
            pendingWork?.cancel(); pending = nil
            doubleTap(usage)
            return
        }
        if let p = pending { pendingWork?.cancel(); pending = nil; singleTap(p.usage) }
        pending = (usage, now)
        let work = DispatchWorkItem { [weak self] in
            guard let self, let p = self.pending else { return }
            self.pending = nil
            self.singleTap(p.usage)
        }
        pendingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + doubleTapWindow, execute: work)
    }

    func singleTap(_ usage: Int) {
        guard started else {
            if usage == usageSpace { started = true; show() }
            return
        }
        guard index < steps.count else { return }
        record(Entry(packet: steps[index].packet, offset: steps[index].offset, result: "key", usage: usage, key: keyName(usage)))
    }

    func doubleTap(_ usage: Int) {
        guard started else { if usage == usageSpace { started = true; show() }; return }
        guard index < steps.count else { return }
        let s = steps[index]
        switch usage {
        case usageSpace: record(Entry(packet: s.packet, offset: s.offset, result: "none"))
        case usageEscape: record(Entry(packet: s.packet, offset: s.offset, result: "nohid"))
        case usageBackspace: undo()
        default: singleTap(usage)
        }
    }

    func record(_ e: Entry) {
        if e.result == "key", let u = e.usage,
           let dup = out.entries.first(where: { $0.usage == u }) {
            say(String(format: "   ⚠️  %@ ya estaba asignada a %@ 0x%02X (queda registrado igual; Backspace ×2 para deshacer)",
                       keyName(u), dup.packet, dup.offset))
        }
        out.entries.append(e)
        let label: String
        switch e.result {
        case "key": label = "✓ \(e.key ?? "?")"
        case "none": label = "· (nada)"
        default: label = "✓ tecla sin código HID (Fn?)"
        }
        say("   \(label)")
        save()
        index += 1
        if index >= steps.count { finish() } else { show() }
    }

    func undo() {
        guard let last = out.entries.popLast() else { say("   (nada para deshacer)"); return }
        index -= 1
        say(String(format: "   ↶ deshecho: %@ 0x%02X", last.packet, last.offset))
        save()
        show()
    }

    func show() {
        let s = steps[index]
        let o = s.offset
        if s.packet == "main" {
            currentFrame = { [kb] in kb.sendDirect(r: [o], g: [o], b: [o], ext: nil) }
        } else {
            if index == mainOffsets.count {
                say("\n── Fase 2: LEDs extendidos (se encienden en ROJO). Puede que no aparezca ninguno. ──")
            }
            currentFrame = { [kb] in kb.sendDirect(r: [], g: [], b: [], ext: [o]) }
        }
        currentFrame?()
        say(String(format: "[%3d/%d] %@ 0x%02X → ¿qué tecla se encendió?", index + 1, steps.count, s.packet, o))
    }

    func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(atPath: "calibration", withIntermediateDirectories: true)
        if let data = try? enc.encode(out) { FileManager.default.createFile(atPath: outputPath, contents: data) }
    }

    func finish() {
        let keys = out.entries.filter { $0.result == "key" }
        let usages = keys.compactMap(\.usage)
        let dups = Set(usages.filter { u in usages.filter { $0 == u }.count > 1 })
        say("""

        ── Listo ──────────────────────────────────────────────────────────
        Teclas mapeadas:            \(keys.count)
        Teclas sin código HID (Fn): \(out.entries.filter { $0.result == "nohid" }.count)
        Posiciones vacías:          \(out.entries.filter { $0.result == "none" }.count)
        Duplicadas:                 \(dups.isEmpty ? "ninguna" : dups.map(keyName).joined(separator: ", "))
        Guardado en \(outputPath)
        """)
        cleanup()
        exit(0)
    }

    func cleanup() {
        currentFrame = nil
        if let p = restoreProfile { kb.selectProfile(p) }  // salir del modo directo
        restoreTerminal()
    }
}

// MARK: - main

let args = Set(CommandLine.arguments.dropFirst())
guard let kb = Keyboard(needsInput: !args.contains("--check")) else { exit(1) }

if args.contains("--check") {
    if let p = kb.activeProfile() { say("✓ Conexión OK. Perfil activo: \(p)") } else { say("✗ El teclado no respondió."); exit(1) }
    exit(0)
}

let cal = Calibrator(kb: kb, reset: args.contains("--reset"))
Calibrator.shared = cal

IOHIDManagerRegisterInputValueCallback(kb.manager, { _, _, _, value in
    let el = IOHIDValueGetElement(value)
    guard IOHIDElementGetUsagePage(el) == 0x07 else { return }
    let usage = Int(IOHIDElementGetUsage(el))
    guard (0x04...0xE7).contains(usage), IOHIDValueGetIntegerValue(value) == 1 else { return }
    Calibrator.shared.keyDown(usage)
}, nil)
IOHIDManagerScheduleWithRunLoop(kb.manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

signal(SIGINT, SIG_IGN)
let sigint = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sigint.setEventHandler {
    say("\nInterrumpido. Progreso guardado en \(outputPath) (\(cal.index)/\(cal.steps.count)).")
    cal.cleanup()
    exit(130)
}
sigint.resume()

enterQuietTerminal()
cal.begin()
RunLoop.main.run()
