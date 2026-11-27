import AlloyFPSKit
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selection) {
            Section("Perfiles") {
                ForEach(model.profiles) { profile in
                    ProfileRow(profile: profile, isActive: model.activeProfile == profile.id)
                        .tag(profile.id)
                }
            }
            Section("Teclado") {
                DeviceRow()
            }
        }
        .listStyle(.sidebar)
    }
}

private struct ProfileRow: View {
    let profile: Profile
    let isActive: Bool

    var body: some View {
        HStack(spacing: 10) {
            MiniKeyboard(colors: profile.colors)
                .frame(width: 54, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text("Perfil \(profile.id)")
                    .font(.body.weight(.medium))
                Text(isActive ? "Fn + F\(profile.id) · Activo" : "Fn + F\(profile.id)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let theme = profile.theme {
                    Text(theme)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if profile.hasUnsavedChanges == true {
                Circle()
                    .fill(.orange)
                    .frame(width: 7, height: 7)
                    .help("Hay cambios sin guardar en el teclado")
            }
        }
        .padding(.vertical, 3)
    }
}

private struct DeviceRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "keyboard")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text("Alloy FPS RGB").lineLimit(1)
                HStack(spacing: 4) {
                    Circle().fill(dotColor).frame(width: 6, height: 6)
                    Text(statusText).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .selectionDisabled()
    }

    private var dotColor: Color {
        switch model.status {
        case .connected: .green
        case .searching: .secondary
        case .failed: .orange
        }
    }

    private var statusText: String {
        switch model.status {
        case .connected: "Conectado"
        case .searching: "No conectado"
        case .failed: "No disponible"
        }
    }
}
