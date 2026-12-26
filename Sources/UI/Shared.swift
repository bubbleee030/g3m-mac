import SwiftUI
import UniformTypeIdentifiers

/// One choice in a list where exactly one row is selected.
struct ChoiceRow: View {
    let title: String
    var detail: String?
    let isSelected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if let detail { Text(detail).foregroundStyle(.secondary) }
                Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint).opacity(isSelected ? 1 : 0)
            }
            .frame(minHeight: 24).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

extension AppModel {
    /// A control bound to one stored setting; changing it writes to the mouse.
    func binding(_ field: MouseState.Field) -> Binding<UInt8> {
        Binding(get: { self.state[field] }, set: { value in self.edit { $0[field] = value } })
    }
    func toggle(_ field: MouseState.Field) -> Binding<Bool> {
        Binding(get: { self.state[field] == 1 }, set: { on in self.edit { $0[field] = on ? 1 : 0 } })
    }
}

@MainActor enum FilePanel {
    static func open(_ extensions: [String]) -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = extensions.compactMap { UTType(filenameExtension: $0) }
        return panel.runModal() == .OK ? panel.url : nil
    }
    static func save(name: String, extension ext: String) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name.replacing("/", with: "-") + "." + ext
        if let type = UTType(filenameExtension: ext) { panel.allowedContentTypes = [type] }
        return panel.runModal() == .OK ? panel.url : nil
    }
}
