import AlloyFPSKit
import SwiftUI
import UniformTypeIdentifiers

/// Galería de temas. Al elegir uno se carga en el perfil seleccionado, sin guardarlo.
struct ThemesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 210, maximum: 260), spacing: 14)]

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section("Tu imagen") {
                        ImageCard { pickImage() }
                    }
                    ForEach(ThemeLibrary.sections, id: \.title) { section in
                        self.section(section.title) {
                            ForEach(section.entries) { entry in
                                ThemeCard(entry: entry) {
                                    model.applyTheme(entry.theme.name, colors: entry.colors)
                                    dismiss()
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .frame(minWidth: 760, idealWidth: 820, minHeight: 560, idealHeight: 640)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Temas").font(.title2.weight(.semibold))
                Text("Se cargan en el Perfil \(model.selection). Puedes ajustarlos y después guardarlos en el teclado.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Listo") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(20)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 14, content: content)
        }
    }

    private func pickImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Elige una imagen: cada tecla tomará el color de la parte que queda debajo."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if model.applyImage(url) { dismiss() }
    }
}

private struct ThemeCard: View {
    let entry: ThemeLibrary.Entry
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                MiniKeyboard(colors: entry.colors)
                    .frame(height: 74)
                    .shadow(color: .black.opacity(0.25), radius: hovering ? 8 : 3, y: 2)
                Text(entry.theme.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(entry.theme.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3, reservesSpace: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(hovering ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: hovering ? 2 : 1)
            )
            .scaleEffect(hovering ? 1.015 : 1)
            .animation(.snappy(duration: 0.18), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Aplicar «\(entry.theme.name)» al perfil")
    }
}

private struct ImageCard: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(LinearGradient(colors: [.pink, .orange, .yellow, .green, .cyan, .blue, .purple],
                                             startPoint: .leading, endPoint: .trailing).opacity(0.85))
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(.white)
                        .shadow(radius: 3)
                }
                .frame(height: 74)
                Text("Desde una imagen…").font(.headline)
                Text("Una foto, un logo o un degradado: cada tecla toma el color de lo que queda debajo. También puedes arrastrar una imagen sobre el teclado.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3, reservesSpace: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(hovering ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: hovering ? 2 : 1)
            )
            .scaleEffect(hovering ? 1.015 : 1)
            .animation(.snappy(duration: 0.18), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
