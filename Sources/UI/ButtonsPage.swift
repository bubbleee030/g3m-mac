import SwiftUI

struct ButtonsPage: View {
    @Environment(AppModel.self) private var model
    @State private var button = 0
    var body: some View {
        MouseDrawing(selection: $button, titles: (0..<MouseState.buttonCount).map { ButtonActions.title($0, in: model.state) }, light: model.state.color(Int(model.state[.currentStage])))
            .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
            .inspector(isPresented: .constant(true)) {
                ActionEditor(button: button).id(button).inspectorColumnWidth(min: 280, ideal: 330, max: 400)
            }
    }
}

private struct ActionEditor: View {
    let button: Int
    @Environment(AppModel.self) private var model
    @State private var chosen: ActionCategory?
    @State private var recorded: [KeyNames.Code] = []

    private var binding: ButtonBinding { model.state.binding(button) }
    private var category: ActionCategory { chosen ?? ActionCategory(button, in: model.state) }

    var body: some View {
        Form {
            Section(ButtonActions.buttonName(button)) {
                Picker(L("Action", "功能"), selection: Binding(get: { category }, set: choose)) {
                    ForEach(ActionCategory.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                }
                LabeledContent(L("Current", "目前"), value: ButtonActions.title(button, in: model.state))
            }
            options
        }
        .formStyle(.grouped)
        .onAppear {
            if binding.type == ButtonBinding.Kind.shortcut, let events = model.state.shortcuts[button], !ButtonActions.isMedia(events) {
                recorded = events.filter(\.isDown).map { .init(type: $0.type, value: $0.value) }
            }
        }
    }
    /// Actions without options apply at once; the others wait for a choice below.
    private func choose(_ new: ActionCategory) {
        chosen = new
        guard new != ActionCategory(button, in: model.state) else { return }
        switch new {
        case .off: set(.init(type: ButtonBinding.Kind.off, param1: 0, param2: 0))
        case .polling: set(.init(type: ButtonBinding.Kind.pollingSwitch, param1: 0, param2: 0))
        case .fire: set(.init(type: ButtonBinding.Kind.fire, param1: 50, param2: 0))
        default: break
        }
    }
    private func set(_ value: ButtonBinding) { model.edit { $0.setBinding(button, value) } }

    @ViewBuilder private var options: some View {
        switch category {
        case .mouse: list(ButtonActions.mouse)
        case .dpi: list(ButtonActions.dpi)
        case .scroll: list(ButtonActions.scroll)
        case .media:
            shortcuts(nil, ButtonActions.media)
            shortcuts(L("Browser", "瀏覽器"), ButtonActions.browser)
        case .fire: FireOptions(button: button)
        case .polling: note(L("Each press moves to the next polling rate.", "每按一次切換到下一個回報率。"))
        case .off: note(L("Pressing this button does nothing.", "按下此按鍵不會有任何動作。"))
        case .keyboard: keyboard
        case .macro: macros
        }
    }
    private func note(_ text: String) -> some View { Section { Text(text).foregroundStyle(.secondary) } }
    private func list(_ choices: [ActionChoice]) -> some View {
        Section {
            ForEach(choices) { item in
                ChoiceRow(title: item.title, isSelected: binding.type == item.binding.type && binding.param1 == item.binding.param1) { set(item.binding) }
            }
        }
    }
    @ViewBuilder private var keyboard: some View {
        Section(L("Your Shortcut", "自訂快捷鍵")) {
            ShortcutField(keys: $recorded) { keys in model.edit { $0.setShortcut(button, ShortcutRecord.events(for: keys)) } }
        }
        shortcuts(L("Mac Shortcuts", "Mac 快捷鍵"), ButtonActions.macShortcuts)
    }
    private func shortcuts(_ header: String?, _ choices: [(String, [KeyNames.Code])]) -> some View {
        Section {
            ForEach(choices, id: \.0) { title, keys in
                let events = ShortcutRecord.events(for: keys)
                ChoiceRow(title: title, detail: ButtonActions.isMedia(events) ? nil : ButtonActions.shortcutTitle(events),
                          isSelected: binding.type == ButtonBinding.Kind.shortcut && model.state.shortcuts[button] == events) {
                    if !ButtonActions.isMedia(events) { recorded = keys }
                    model.edit { $0.setShortcut(button, events) }
                }
            }
        } header: { if let header { Text(header) } }
    }
    @ViewBuilder private var macros: some View {
        let ready = model.macros.filter { $0.file.events.count >= 2 }
        if ready.isEmpty {
            note(L("Record a macro in Macros first, then choose it here.", "請先在「巨集」錄製，再回到這裡選取。"))
        } else {
            Section {
                ForEach(ready) { macro in
                    ChoiceRow(title: macro.file.title, isSelected: model.buttons(using: macro.file).contains(button)) {
                        model.edit { try $0.setMacro(button, macro.file) }
                    }
                }
            }
        }
    }
}

private struct FireOptions: View {
    let button: Int
    @Environment(AppModel.self) private var model
    @State private var interval = 50.0
    private var binding: ButtonBinding { model.state.binding(button) }
    var body: some View {
        Section {
            LabeledContent(L("Time between clicks", "點擊間隔")) { Text("\(Int(interval)) ms").monospacedDigit() }
            Slider(value: $interval, in: 10...255) { if !$0 { apply(count: binding.param2) } }
                .labelsHidden().accessibilityLabel(L("Time between clicks", "點擊間隔"))
            Picker(L("Clicks per press", "每次點擊數"), selection: Binding(get: { binding.param2 }, set: apply)) {
                Text(L("Until released", "按住時持續")).tag(UInt8(0))
                ForEach(1..<4) { Text("\($0)").tag(UInt8($0)) }
            }
        } footer: { Text(L("Repeats the left click.", "重複送出左鍵點擊。")).foregroundStyle(.secondary) }
        .onAppear { interval = Double(max(binding.param1, 10)) }
    }
    private func apply(count: UInt8) {
        model.edit { $0.setBinding(button, .init(type: ButtonBinding.Kind.fire, param1: UInt8(interval), param2: count)) }
    }
}
