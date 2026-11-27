import AppKit
import IOKit.hid
import AlloyFPSKit
import SwiftUI

struct Profile: Codable, Identifiable, Equatable {
    let id: Int                     // 1–3 (Fn+F1…F3)
    var colors: KeyColors
    var brightness = 100            // 0–100
    var saved: KeyColors?           // lo último que guardamos en el teclado
    var savedBrightness: Int?

    init(id: Int, colors: KeyColors) {
        self.id = id
        self.colors = colors
    }

    /// `nil` si no sabemos qué tiene guardado el teclado (nunca lo guardamos desde la app).
    var hasUnsavedChanges: Bool? {
        guard let saved else { return nil }
        return saved != colors || savedBrightness != brightness
    }

    // Decodificación tolerante: los archivos de versiones anteriores no tienen brillo.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        colors = try c.decode(KeyColors.self, forKey: .colors)
        brightness = try c.decodeIfPresent(Int.self, forKey: .brightness) ?? 100
        saved = try c.decodeIfPresent(KeyColors.self, forKey: .saved)
        savedBrightness = try c.decodeIfPresent(Int.self, forKey: .savedBrightness)
    }
}

enum ConnectionStatus: Equatable {
    case searching
    case connected
    case failed(String)
}

struct Toast: Equatable, Identifiable {
    let id = UUID()
    let message: String
    let symbol: String
}

@MainActor @Observable
final class AppModel {
    var profiles: [Profile]
    var selection: Int = 1 { didSet { if selection != oldValue { refreshPreview() } } }
    var brush = RGB(0, 170, 255)
    var recentColors: [RGB] = []
    var livePreview = true { didSet { if livePreview != oldValue { livePreviewChanged() } } }
    var status: ConnectionStatus = .searching
    var activeProfile: Int?
    var isSaving = false
    var toast: Toast?
    var hoveredKey: UInt8?
    var needsPermission = false
    var legends = KeyLegends.current()

    private var undoStack: [Int: [KeyColors]] = [:]
    private var redoStack: [Int: [KeyColors]] = [:]

    @ObservationIgnored private var device: AlloyFPSDevice?
    /// El teclado está mostrando una versión temporal (modo directo).
    @ObservationIgnored private var isPreviewing = false
    /// Perfil al que le subimos el brillo a 100 % para que la vista previa pueda mostrar
    /// cualquier brillo. Hay que devolverle el suyo al terminar la vista previa.
    private var boostedProfile: Int?
    /// Evita que seguir un cambio de perfil hecho en el teclado dispare la vista previa.
    @ObservationIgnored private var followingKeyboard = false
    @ObservationIgnored private let monitor = AlloyFPSMonitor()
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    init() {
        profiles = [
            Profile(id: 1, colors: AlloyFPSLayout.solid(RGB(255, 0, 0))),
            Profile(id: 2, colors: AlloyFPSLayout.solid(RGB(0, 255, 0))),
            Profile(id: 3, colors: AlloyFPSLayout.solid(RGB(0, 0, 255))),
        ]
        loadFromDisk()

        monitor.onChange = { [weak self] state in
            MainActor.assumeIsolated { self?.deviceChanged(state) }
        }
        monitor.start()

        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.legends = KeyLegends.current() }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshActiveProfile() }
        }
    }

    // MARK: - Perfil seleccionado

    var current: Profile { profiles[selection - 1] }

    var currentColors: KeyColors {
        get { profiles[selection - 1].colors }
        set {
            profiles[selection - 1].colors = newValue
            persist()
            refreshPreview()
        }
    }

    var brightness: Int {
        get { profiles[selection - 1].brightness }
        set {
            profiles[selection - 1].brightness = newValue
            persist()
            refreshPreview()
        }
    }

    var isConnected: Bool { status == .connected }
    var canUndo: Bool { !(undoStack[selection] ?? []).isEmpty }
    var canRedo: Bool { !(redoStack[selection] ?? []).isEmpty }

    func legend(for key: KeyDefinition) -> String {
        key.usage.flatMap { legends[$0] } ?? key.label
    }

    // MARK: - Edición

    /// Llamar antes de un cambio para poder deshacerlo.
    func checkpoint() {
        undoStack[selection, default: []].append(currentColors)
        if undoStack[selection]!.count > 100 { undoStack[selection]!.removeFirst() }
        redoStack[selection] = []
    }

    func paint(_ key: UInt8) {
        guard currentColors[key] != brush else { return }
        currentColors[key] = brush
    }

    func finishStroke() { remember(brush) }

    func pickColor(_ key: UInt8) {
        if let c = currentColors[key] { brush = c }
    }

    /// Teclas de una zona según la distribución activa: en español la Ñ es una letra,
    /// aunque físicamente ocupe la posición del ";" estándar.
    func keys(in group: KeyGroup) -> [KeyDefinition] {
        func isLetter(_ key: KeyDefinition) -> Bool {
            guard let u = key.usage, AlloyFPSLayout.symbolUsages.contains(u),
                  let legend = legends[u], legend.count == 1 else { return false }
            return legend.first!.isLetter
        }
        switch group {
        case .letters:
            return AlloyFPSLayout.keys.filter { $0.groups.contains(.letters) || isLetter($0) }
        case .symbols:
            return AlloyFPSLayout.keys.filter { $0.groups.contains(.symbols) && !isLetter($0) }
        default:
            return AlloyFPSLayout.keys(in: group)
        }
    }

    func fill(_ group: KeyGroup?) {
        checkpoint()
        var colors = currentColors
        for key in group.map(keys(in:)) ?? AlloyFPSLayout.keys { colors[key.id] = brush }
        currentColors = colors
        remember(brush)
    }

    func turnOffAll() {
        checkpoint()
        currentColors = AlloyFPSLayout.solid(.off)
    }

    func undo() {
        guard let previous = undoStack[selection]?.popLast() else { return }
        redoStack[selection, default: []].append(currentColors)
        currentColors = previous
    }

    func redo() {
        guard let next = redoStack[selection]?.popLast() else { return }
        undoStack[selection, default: []].append(currentColors)
        currentColors = next
    }

    private func remember(_ color: RGB) {
        recentColors.removeAll { $0 == color }
        recentColors.insert(color, at: 0)
        recentColors = Array(recentColors.prefix(8))
        persist()
    }

    // MARK: - Teclado

    func save() {
        guard let device, !isSaving else { return }
        isSaving = true
        let profile = selection
        if boostedProfile == profile {
            boostedProfile = nil  // el guardado escribe el brillo de todas formas
        } else {
            restoreHardwareBrightness()
        }
        let colors = currentColors
        let brightness = self.brightness
        device.write(profile: profile, colors: colors, brightness: brightness) { [weak self] result in
            guard let self else { return }
            self.isSaving = false
            switch result {
            case .success:
                self.profiles[profile - 1].saved = colors
                self.profiles[profile - 1].savedBrightness = brightness
                self.activeProfile = profile
                self.isPreviewing = false  // guardar ya activa el perfil en el teclado
                self.persist()
                self.show("Guardado en el perfil \(profile)", symbol: "checkmark.circle.fill")
            case .failure(let error):
                self.show(error.localizedDescription, symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    /// Muestra en el teclado lo que tiene guardado el perfil seleccionado.
    func activate() {
        guard let device else { return }
        let profile = selection
        isPreviewing = false
        restoreHardwareBrightness()
        device.select(profile: profile) { [weak self] result in
            if case .success = result {
                self?.activeProfile = profile
                self?.show("Perfil \(profile) activo", symbol: "keyboard")
            }
        }
    }

    func retryConnection() {
        status = .searching
        monitor.retry()
    }

    func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    /// Al cerrar la app: si quedó en vista previa, volver al perfil guardado.
    func restoreKeyboardNow() {
        guard isPreviewing, let device else { return }
        restoreHardwareBrightness(wait: true)
        device.selectNow(profile: activeProfile ?? selection)
    }

    /// Con la vista previa activa:
    /// - si el perfil tiene cambios sin guardar, el teclado muestra la versión temporal y la sostiene;
    /// - si no, muestra el perfil guardado y el teclado vuelve a funcionar solo (Fn+F1…F3, etc.).
    private func refreshPreview() {
        guard livePreview, !followingKeyboard, let device else { return }
        if current.hasUnsavedChanges == false {
            guard isPreviewing || activeProfile != selection else { return }
            isPreviewing = false
            restoreHardwareBrightness()
            let profile = selection
            device.select(profile: profile) { [weak self] result in
                if case .success = result { self?.activeProfile = profile }
            }
        } else {
            isPreviewing = true
            if brightness > keyboardBrightness { boostHardwareBrightness() }
            device.preview(previewFrame())
        }
    }

    /// Sube a 100 % el brillo del perfil activo para que la vista previa no tenga tope.
    /// Solo con perfiles guardados desde la app: hace falta conocer su configuración.
    private func boostHardwareBrightness() {
        guard boostedProfile == nil, let device, let active = activeProfile,
              let saved = profiles[active - 1].saved,
              let savedBrightness = profiles[active - 1].savedBrightness, savedBrightness < 100
        else { return }
        boostedProfile = active
        device.setBrightness(profile: active, savedColors: saved, brightness: 100)
    }

    /// Devuelve al perfil su brillo guardado, si se lo habíamos subido.
    private func restoreHardwareBrightness(wait: Bool = false) {
        guard let profile = boostedProfile, let device else { return }
        boostedProfile = nil
        guard let saved = profiles[profile - 1].saved,
              let savedBrightness = profiles[profile - 1].savedBrightness else { return }
        device.setBrightness(profile: profile, savedColors: saved, brightness: savedBrightness, wait: wait)
    }

    /// Brillo que tiene ahora el teclado: el del perfil activo, si lo guardamos desde la app.
    /// (Si se cambió con Fn+↑/↓ no lo sabemos: el teclado no lo informa.)
    private var keyboardBrightness: Int {
        if let boosted = boostedProfile, boosted == activeProfile { return 100 }
        return activeProfile.flatMap { profiles[$0 - 1].savedBrightness } ?? 100
    }

    /// El teclado aplica su propio brillo a la vista previa, así que escalamos los
    /// colores para que el resultado se parezca al brillo elegido.
    private func previewFrame() -> KeyColors {
        let hardware = keyboardBrightness
        guard hardware > 0, brightness < hardware else { return currentColors }
        let factor = Double(brightness) / Double(hardware)
        return currentColors.mapValues { c in
            RGB(UInt8((Double(c.r) * factor).rounded()),
                UInt8((Double(c.g) * factor).rounded()),
                UInt8((Double(c.b) * factor).rounded()))
        }
    }

    /// Si el brillo elegido supera el del teclado, la vista previa no puede mostrarlo
    /// hasta guardar. Devuelve el tope en ese caso.
    var previewBrightnessCap: Int? {
        guard livePreview, isConnected, current.hasUnsavedChanges != false, boostedProfile == nil,
              !canBoost else { return nil }
        let hardware = keyboardBrightness
        return brightness > hardware ? hardware : nil
    }

    /// Se puede subir el brillo del perfil activo si lo guardamos desde la app.
    private var canBoost: Bool {
        guard let active = activeProfile else { return false }
        return profiles[active - 1].saved != nil && profiles[active - 1].savedBrightness != nil
    }

    private func livePreviewChanged() {
        if livePreview {
            refreshPreview()
        } else if let device, isPreviewing {
            isPreviewing = false
            restoreHardwareBrightness()
            device.select(profile: activeProfile ?? selection)
        }
    }

    private func refreshActiveProfile() {
        // Consultar no es seguro durante la vista previa: podría sacar al teclado del modo directo.
        guard let device, !livePreview else { return }
        device.activeProfile { [weak self] result in
            if case .success(let p) = result, FPSProtocol.profiles.contains(p) { self?.activeProfile = p }
        }
    }

    private func deviceChanged(_ state: AlloyFPSMonitor.State) {
        switch state {
        case .connected(let d):
            device = d
            status = .connected
            d.onProfileSwitch = { [weak self] profile in
                MainActor.assumeIsolated { self?.keyboardSwitched(to: profile) }
            }
            d.startListening()
            restoreHardwareBrightness()  // por si se desconectó en plena vista previa
            d.activeProfile { [weak self] result in
                guard let self else { return }
                if case .success(let p) = result, FPSProtocol.profiles.contains(p) {
                    self.activeProfile = p
                    self.selection = p
                }
                self.refreshPreview()
            }
        case .disconnected:
            device = nil
            status = .searching
            activeProfile = nil
        case .failed(let error):
            device = nil
            status = .failed(error.localizedDescription)
            if (error as? AlloyFPSError) == .notPermitted {
                needsPermission = true
                IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)  // muestra el aviso del sistema
            }
        }
    }

    /// Se cambió de perfil con Fn+F1…F3: soltar la vista previa y seguir al teclado.
    /// Los cambios sin guardar del perfil anterior quedan en la app.
    private func keyboardSwitched(to profile: Int) {
        device?.stopPreview()
        isPreviewing = false
        restoreHardwareBrightness()
        activeProfile = profile
        followingKeyboard = true
        selection = profile
        followingKeyboard = false
        show("Perfil \(profile) activado desde el teclado", symbol: "keyboard")
    }

    func show(_ message: String, symbol: String) {
        toastTask?.cancel()
        withAnimation(.snappy) { toast = Toast(message: message, symbol: symbol) }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth) { self?.toast = nil }
        }
    }

    // MARK: - Persistencia

    private struct Stored: Codable {
        var profiles: [Profile]
        var brush: RGB
        var recentColors: [RGB]
    }

    private static var storeURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Keyglow", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("profiles.json")
    }

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: Self.storeURL),
              let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.profiles.count == 3 else { return }
        profiles = stored.profiles
        brush = stored.brush
        recentColors = stored.recentColors
    }

    private func persist() {
        let stored = Stored(profiles: profiles, brush: brush, recentColors: recentColors)
        if let data = try? JSONEncoder().encode(stored) {
            try? data.write(to: Self.storeURL, options: .atomic)
        }
    }
}
