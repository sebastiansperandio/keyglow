import AppKit
import SwiftUI

@main
struct KeyglowApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        Window("Keyglow", id: "main") {
            ContentView()
                .environment(appDelegate.model)
                .frame(minWidth: 980, minHeight: 560)
        }
        .defaultSize(width: 1280, height: 680)
        .commands { KeyglowCommands(model: appDelegate.model) }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Necesario cuando se ejecuta con `swift run`, fuera de un .app.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        model.restoreKeyboardNow()
    }
}

private struct KeyglowCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) {
            Button("Deshacer", action: model.undo)
                .keyboardShortcut("z")
                .disabled(!model.canUndo)
            Button("Rehacer", action: model.redo)
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!model.canRedo)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Guardar en el teclado", action: model.save)
                .keyboardShortcut("s")
                .disabled(!model.isConnected)
        }
        CommandGroup(replacing: .newItem) {}
        CommandMenu("Teclado") {
            ForEach(1...3, id: \.self) { p in
                Button("Perfil \(p)") { model.selection = p }
                    .keyboardShortcut(KeyEquivalent(Character("\(p)")))
            }
            Divider()
            Button("Temas…") { model.showingThemes = true }
                .keyboardShortcut("t")
            Divider()
            Button("Activar en el teclado", action: model.activate)
                .keyboardShortcut(.return)
                .disabled(!model.isConnected)
            Toggle("Vista previa en vivo", isOn: Binding(get: { model.livePreview }, set: { model.livePreview = $0 }))
                .keyboardShortcut("p", modifiers: [.command, .shift])
            Toggle("Ajustar colores a los LEDs", isOn: Binding(get: { model.colorCorrection },
                                                              set: { model.colorCorrection = $0 }))
        }
    }
}
