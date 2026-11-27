import AlloyFPSKit
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var showInspector = true

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 300)
        } detail: {
            EditorView()
                .inspector(isPresented: $showInspector) {
                    InspectorView()
                        .inspectorColumnWidth(min: 260, ideal: 280, max: 340)
                }
        }
        .sheet(isPresented: $model.showingThemes) {
            ThemesView()
        }
        .navigationTitle("Perfil \(model.selection)")
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { model.showingThemes = true } label: {
                    Label("Temas", systemImage: "paintpalette")
                }
                .help("Elegir un tema o pintar desde una imagen (⌘T)")

                Toggle(isOn: $model.livePreview) {
                    Label("Vista previa en vivo", systemImage: "eye")
                }
                .help("Muestra los cambios en el teclado mientras pintas, sin guardarlos")

                Button { showInspector.toggle() } label: {
                    Label("Inspector", systemImage: "sidebar.right")
                }
                .help("Mostrar u ocultar el inspector")
            }
        }
    }

    private var subtitle: String {
        if !model.isConnected { return "Teclado no conectado" }
        switch model.current.hasUnsavedChanges {
        case true?: return "Fn + F\(model.selection) · Cambios sin guardar"
        case false?: return "Fn + F\(model.selection) · Guardado en el teclado"
        case nil: return "Fn + F\(model.selection)"
        }
    }
}

private struct EditorView: View {
    @Environment(AppModel.self) private var model
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            if let banner {
                StatusBanner(banner: banner, onRetry: retry, onOpenSettings: model.openPrivacySettings)
                    .padding([.horizontal, .top], 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            KeyboardCanvas()
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .dropDestination(for: URL.self) { urls, _ in
                    guard let url = urls.first else { return false }
                    return model.applyImage(url)
                } isTargeted: { dropTargeted = $0 }
                .overlay {
                    if dropTargeted {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                            .padding(12)
                            .overlay(Label("Suelta la imagen para pintar el teclado", systemImage: "photo")
                                .font(.headline)
                                .padding(10)
                                .background(.regularMaterial, in: Capsule()))
                    }
                }

            ActionBar(hint: hint)
        }
        .background(CanvasBackground())
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 76)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: model.status)
    }

    private var hint: String {
        "Clic y arrastra para pintar  ·  ⌥ clic para tomar un color  ·  ⌘Z para deshacer"
    }

    private func retry() { model.retryConnection() }

    private var banner: Banner? {
        switch model.status {
        case .connected:
            return nil
        case .searching:
            return Banner(symbol: "cable.connector", title: "Conecta tu HyperX Alloy FPS RGB",
                          message: "Puedes seguir editando; los cambios se guardan cuando el teclado esté conectado.",
                          canRetry: false)
        case .failed(let message):
            if model.needsPermission {
                return Banner(symbol: "lock.shield", title: "Keyglow necesita permiso para usar el teclado",
                              message: "Actívalo en Ajustes del Sistema → Privacidad y seguridad → Monitorización de entrada. Después vuelve a abrir Keyglow.",
                              canRetry: true, opensSettings: true)
            }
            return Banner(symbol: "exclamationmark.triangle", title: "No se puede usar el teclado",
                          message: message, canRetry: true)
        }
    }
}

private struct Banner {
    let symbol: String
    let title: String
    let message: String
    let canRetry: Bool
    var opensSettings = false
}

private struct CanvasBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            RadialGradient(colors: [Color.primary.opacity(scheme == .dark ? 0.05 : 0.03), .clear],
                           center: .center, startRadius: 0, endRadius: 700)
        }
        .ignoresSafeArea()
    }
}

private struct StatusBanner: View {
    let banner: Banner
    let onRetry: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: banner.symbol)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(banner.title).font(.headline)
                Text(banner.message).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if banner.opensSettings {
                Button("Abrir Ajustes", action: onOpenSettings)
                    .buttonStyle(.borderedProminent)
            }
            if banner.canRetry {
                Button("Reintentar", action: onRetry)
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))
    }
}

private struct ToastView: View {
    let toast: Toast

    var body: some View {
        Label(toast.message, systemImage: toast.symbol)
            .font(.callout.weight(.medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.separator))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
    }
}

/// Barra inferior con las acciones principales: activar y guardar en el teclado.
private struct ActionBar: View {
    @Environment(AppModel.self) private var model
    let hint: String

    var body: some View {
        HStack(spacing: 12) {
            Text(hint)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 16)

            Button("Activar", action: model.activate)
                .controlSize(.large)
                .help("Muestra en el teclado lo que tiene guardado este perfil (⌘↩)")
                .disabled(!model.isConnected)

            Button(action: model.save) {
                HStack(spacing: 6) {
                    if model.isSaving {
                        ProgressView().controlSize(.small)
                        Text("Guardando…")
                    } else if model.current.hasUnsavedChanges == false {
                        Image(systemName: "checkmark")
                        Text("Guardado en Perfil \(model.selection)")
                    } else {
                        Image(systemName: "square.and.arrow.down")
                        Text("Guardar en Perfil \(model.selection)")
                    }
                }
                .frame(minWidth: 170)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .help("Guarda los colores en la memoria del teclado (⌘S). Quedan aunque lo desconectes.")
            .disabled(!model.isConnected || model.isSaving || model.current.hasUnsavedChanges == false)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
