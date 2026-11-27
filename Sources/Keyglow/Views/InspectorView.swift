import AlloyFPSKit
import SwiftUI

struct InspectorView: View {
    @Environment(AppModel.self) private var model

    private let zones: [(label: String, symbol: String, group: KeyGroup?)] = [
        ("Todo", "square.grid.3x3.fill", nil),
        ("WASD", "scope", .wasd),
        ("Letras", "textformat.abc", .letters),
        ("Números", "number", .numbers),
        ("Símbolos", "textformat.alt", .symbols),
        ("F1–F12", "f.cursive", .function),
        ("Modificadores", "command", .modifiers),
        ("Edición", "return", .editing),
        ("Navegación", "arrow.up.and.down.text.horizontal", .navigation),
        ("Flechas", "arrow.up.arrow.down", .arrows),
        ("Numérico", "rectangle.split.3x3", .numpad),
    ]

    var body: some View {
        @Bindable var model = model
        Form {
            ThemeSection()

            Section("Color") {
                ColorPicker("Pincel", selection: Binding(
                    get: { Color(model.brush) },
                    set: { model.brush = RGB($0) }
                ), supportsOpacity: false)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                    ForEach(Palette.colors, id: \.name) { entry in
                        Button { model.brush = entry.rgb } label: {
                            Swatch(color: entry.rgb, isSelected: model.brush == entry.rgb, size: 20)
                        }
                        .buttonStyle(.plain)
                        .help(entry.name)
                    }
                }
                .padding(.vertical, 2)

                if !model.recentColors.isEmpty {
                    LabeledContent("Recientes") {
                        HStack(spacing: 0) {
                            ForEach(model.recentColors.prefix(6), id: \.self) { c in
                                Button { model.brush = c } label: { Swatch(color: c, size: 16) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            Section {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(zones, id: \.label) { zone in
                        Button { model.fill(zone.group) } label: {
                            Label(zone.label, systemImage: zone.symbol)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .controlSize(.regular)
                    }
                }
                Button(role: .destructive, action: model.turnOffAll) {
                    Label("Apagar todas", systemImage: "lightbulb.slash")
                }
            } header: {
                Text("Pintar zona")
            } footer: {
                Text("Aplica el color del pincel a un grupo de teclas.")
            }

            Section {
                LabeledContent("Efecto", value: "Estático")
            } header: {
                Text("Efecto")
            } footer: {
                Text("Ola, respiración y ciclo de color llegan en una próxima versión.")
            }

            Section {
                HStack(spacing: 10) {
                    Image(systemName: "sun.min").foregroundStyle(.secondary)
                    Slider(value: Binding(
                        get: { Double(model.brightness) },
                        set: { model.brightness = Int($0.rounded()) }
                    ), in: 5...100, step: 5)
                    .frame(maxWidth: .infinity)
                    .labelsHidden()
                    Image(systemName: "sun.max.fill").foregroundStyle(.secondary)
                    Text("\(model.brightness) %")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
            } header: {
                Text("Brillo")
            } footer: {
                if let cap = model.previewBrightnessCap {
                    Label("La vista previa llega hasta \(cap) %, el brillo actual del teclado. Guarda para ver el \(model.brightness) %.",
                          systemImage: "info.circle")
                } else {
                    Text("Se guarda junto con el perfil. En el teclado también puedes cambiarlo con Fn + ↑ / ↓.")
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// El tema del perfil, siempre a la vista: es lo que le da sentido a los colores del teclado.
private struct ThemeSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section("Tema") {
            if let entry = model.currentTheme {
                VStack(alignment: .leading, spacing: 8) {
                    MiniKeyboard(colors: entry.colors)
                        .frame(height: 86)
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.theme.name)
                            .font(.headline)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        if model.currentThemeModified {
                            Text("Modificado")
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.orange.opacity(0.18), in: Capsule())
                                .foregroundStyle(.orange)
                        }
                    }
                    Text(entry.theme.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        if model.currentThemeModified {
                            Button("Restaurar", action: model.restoreTheme)
                                .help("Volver a los colores originales del tema")
                        }
                        Button("Cambiar…") { model.showingThemes = true }
                        Spacer()
                        Button {
                            model.removeThemeLabel()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(.borderless)
                        .help("Quitar el tema de este perfil (los colores quedan)")
                    }
                    .controlSize(.small)
                }
                .padding(.vertical, 4)
            } else {
                Button {
                    model.showingThemes = true
                } label: {
                    Label("Elegir un tema…", systemImage: "paintpalette")
                }
                .help("Minecraft, Mario, GTA y más (⌘T)")
            }
        }
    }
}
