import SwiftUI

struct MacroPage: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            List(selection: $model.selectedMacro) {
                ForEach(model.macros) { macro in
                    HStack {
                        Text(title(macro))
                        Spacer()
                        if model.drafts[macro.id].map({ $0 != macro.file }) ?? false {
                            Circle().fill(.secondary).frame(width: 6, height: 6).accessibilityLabel(L("Not saved", "尚未儲存"))
                        }
                    }
                    .contextMenu { actions(macro) }
                }
            }
            .frame(width: 180)
            Divider()
            Group {
                if let macro = model.macros.first(where: { $0.id == model.selectedMacro }) {
                    MacroEditor(macro: macro).id(macro.id)
                } else {
                    ContentUnavailableView {
                        Label(L("No Macro Selected", "未選取巨集"), systemImage: "list.bullet.rectangle")
                    } description: {
                        Text(L("A macro plays up to 70 key and mouse events from one button.", "巨集可用一個按鍵播放最多 70 個鍵盤與滑鼠動作。"))
                    } actions: {
                        Button(L("New Macro", "新增巨集"), action: model.newMacro)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItemGroup {
                Button(L("New Macro", "新增巨集"), systemImage: "plus", action: model.newMacro)
                Menu {
                    if let macro = model.macros.first(where: { $0.id == model.selectedMacro }) { actions(macro) }
                    Section { Button(L("Import…", "匯入…")) { model.importMacro() } }
                } label: { Label(L("Macro Actions", "巨集動作"), systemImage: "ellipsis") }
                .menuIndicator(.hidden)
            }
            ToolbarItem {
                Button(L("Save", "儲存"), action: model.saveSelectedMacro)
                    .buttonStyle(.borderedProminent).disabled(!model.canSaveMacro)
            }
        }
        .confirmationDialog(L("Delete “\(model.deletingMacro.map(title) ?? "")”?", "刪除「\(model.deletingMacro.map(title) ?? "")」？"), isPresented: Binding(get: { model.deletingMacro != nil }, set: { if !$0 { model.deletingMacro = nil } }), presenting: model.deletingMacro) { macro in
            Button(L("Delete Macro", "刪除巨集"), role: .destructive) { model.deleteMacro(macro.id) }
        } message: { _ in Text(L("Buttons that run it go back to their normal click.", "使用此巨集的按鍵會恢復為原本的功能。")) }
        .onAppear { if !model.macros.contains(where: { $0.id == model.selectedMacro }) { model.selectedMacro = model.macros.first?.id } }
    }
    private func title(_ macro: SavedMacro) -> String { (model.drafts[macro.id] ?? macro.file).title }
    @ViewBuilder private func actions(_ macro: SavedMacro) -> some View {
        Button(L("Duplicate", "複製")) { model.duplicateMacro(macro) }
        Button(L("Export…", "匯出…")) { model.exportMacro(macro) }
        Button(L("Delete…", "刪除…"), role: .destructive) { model.deletingMacro = macro }
    }
}

private struct MacroEditor: View {
    let macro: SavedMacro
    @Environment(AppModel.self) private var model
    @State private var selected: Set<Int> = []
    @State private var recorder = MacroRecorder()

    private var draft: MacroFile { model.drafts[macro.id] ?? macro.file }
    private func change(_ body: (inout MacroFile) -> Void) {
        var file = draft
        body(&file)
        model.drafts[macro.id] = file
    }

    var body: some View {
        events
            .inspector(isPresented: .constant(true)) {
                Form { details; recording; playback }.formStyle(.grouped).inspectorColumnWidth(min: 270, ideal: 290, max: 360)
            }
        .onDisappear { finish() }
    }

    // MARK: Events

    private var events: some View {
        VStack(spacing: 0) {
            List(selection: $selected) {
                ForEach(Array(shownEvents.enumerated()), id: \.offset) { i, event in
                    HStack(spacing: 10) {
                        Text("\(i + 1)").font(.caption).monospacedDigit().foregroundStyle(.tertiary).frame(width: 22, alignment: .trailing)
                        Button { change { $0.events[i].keyState = event.isDown ? 1 : 0 } } label: {
                            Label(event.isDown ? L("Press", "按下") : L("Release", "放開"), systemImage: event.isDown ? "arrow.down" : "arrow.up")
                                .foregroundStyle(event.isDown ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).frame(width: 78, alignment: .leading)
                        }
                        .buttonStyle(.plain).help(L("Click to switch between press and release", "按一下切換按下／放開"))
                        Text(event.label)
                        Spacer()
                        DelayField(milliseconds: event.delay) { value in change { $0.events[i].delay = value } }
                    }
                    .tag(i)
                    .contextMenu { Button(L("Remove", "移除")) { if !selected.contains(i) { selected = [i] }; removeSelected() } }
                }
                .onMove { from, to in change { $0.events.move(fromOffsets: from, toOffset: to) }; selected = [] }
            }
            .onDeleteCommand(perform: removeSelected)
            .overlay {
                if shownEvents.isEmpty {
                    Text(L("Record a sequence, or insert events below.", "錄製一段操作，或從下方插入動作。")).foregroundStyle(.secondary)
                }
            }
            Divider()
            HStack {
                Menu(L("Insert", "插入")) {
                    insertMenu(L("Keyboard", "鍵盤"), KeyNames.keys, InputEvent.Kind.key)
                    insertMenu(L("Modifier", "修飾鍵"), KeyNames.modifiers, InputEvent.Kind.modifier)
                    insertMenu(L("Mouse", "滑鼠"), KeyNames.mouse, InputEvent.Kind.mouse)
                    insertMenu(L("Media", "多媒體"), KeyNames.media, InputEvent.Kind.media)
                }
                .fixedSize().disabled(draft.events.count + 2 > MacroFile.maxEvents)
                Button(L("Remove", "移除"), action: removeSelected).disabled(selected.isEmpty)
                Button(L("Clear All", "全部清除")) { change { $0.events = [] }; selected = [] }.disabled(draft.events.isEmpty)
                Spacer()
                Text("\(shownEvents.count) / \(MacroFile.maxEvents)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(10)
        }
        .disabled(recorder.isRecording)
    }
    private var shownEvents: [InputEvent] { recorder.isRecording ? recorder.events : draft.events }
    private func insertMenu(_ title: String, _ list: [(UInt16, String)], _ type: UInt8) -> some View {
        Menu(title) {
            ForEach(list, id: \.0) { value, name in
                Button(Localized.keyName(name)) {
                    let at = selected.max().map { $0 + 1 } ?? draft.events.count
                    change { $0.events.insert(contentsOf: [.init(type: type, down: true, delay: 50, value: value), .init(type: type, down: false, delay: 50, value: value)], at: min(at, $0.events.count)) }
                    selected = [at + 1]
                }
            }
        }
    }
    private func removeSelected() {
        let gone = selected
        change { file in file.events = file.events.enumerated().filter { !gone.contains($0.offset) }.map(\.element) }
        selected = []
    }

    // MARK: Side panels

    @ViewBuilder private var details: some View {
        Section {
            TextField(L("Name", "名稱"), text: Binding(get: { draft.title }, set: { t in change { $0.title = t } }))
            LabeledContent(L("Button", "按鍵")) {
                let used = model.buttons(using: macro.file)
                Menu(used.isEmpty ? L("None", "無") : used.map(ButtonActions.buttonName).joined(separator: L(", ", "、"))) {
                    ForEach(0..<MouseState.buttonCount, id: \.self) { b in
                        Button(ButtonActions.buttonName(b)) { assign(b) }
                    }
                }
                .fixedSize().disabled(!model.isReady || draft.events.count < 2)
            }
        }
    }
    private func assign(_ button: Int) {
        let file = draft
        if file != macro.file { model.saveMacro(macro.id, file) }
        model.edit { try $0.setMacro(button, file) }
    }
    private var recording: some View {
        Section(L("Record", "錄製")) {
            Picker(L("Timing", "間隔"), selection: $recorder.fixedDelay) {
                Text(L("As recorded", "依實際操作")).tag(false); Text(L("Fixed", "固定")).tag(true)
            }.disabled(recorder.isRecording)
            if recorder.fixedDelay {
                LabeledContent(L("Delay", "延遲")) { DelayField(milliseconds: recorder.delay) { recorder.delay = $0 } }.disabled(recorder.isRecording)
            }
            if recorder.isRecording {
                ClickPad { recorder.receive($0) }.frame(height: 70)
                    .overlay(Text(L("Type, or click here to record mouse buttons", "直接按鍵，或在此點擊錄製滑鼠按鍵")).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 12).allowsHitTesting(false))
                    .background(.quinary, in: .rect(cornerRadius: 8))
            }
            Button { if recorder.isRecording { finish() } else { selected = []; recorder.start() } } label: {
                Label(recorder.isRecording ? L("Stop Recording", "停止錄製") : draft.events.isEmpty ? L("Record", "錄製") : L("Record Again", "重新錄製"), systemImage: recorder.isRecording ? "stop.fill" : "record.circle")
                    .frame(maxWidth: .infinity)
            }
            .tint(.red)
            .onChange(of: recorder.isRecording) { _, now in if !now { finish() } }
            if let warning = recorder.warning { Text(warning).font(.callout).foregroundStyle(.secondary) }
        }
    }
    private func finish() {
        recorder.stop()
        guard let result = recorder.takeResult() else { return }
        change { $0.events = result }
    }
    private var playback: some View {
        Section(L("Playback", "播放")) {
            Picker(L("Repeat", "重複"), selection: Binding(get: { max(draft.PlayType, 252) }, set: { v in change { $0.PlayType = v == 252 ? 1 : v } })) {
                Text(L("Set number", "指定次數")).tag(Int32(252))
                Text(L("Until pressed again", "直到再按一次")).tag(Int32(253))
                Text(L("While held", "按住時持續")).tag(Int32(254))
                Text(L("Until any button", "直到按任意鍵")).tag(Int32(255))
            }
            if draft.PlayType <= 252 {
                LabeledContent(L("Times", "次數")) {
                    HStack(spacing: 6) {
                        Text("\(draft.PlayType)").monospacedDigit()
                        Stepper(L("Times", "次數"), value: Binding(get: { Int(draft.PlayType) }, set: { v in change { $0.PlayType = Int32(v) } }), in: 1...252).labelsHidden()
                    }
                }
            }
        }
    }
}

private struct DelayField: View {
    let milliseconds: UInt32
    let commit: (UInt32) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 4) {
            TextField("", text: $text).textFieldStyle(.roundedBorder).frame(width: 62).multilineTextAlignment(.trailing).monospacedDigit()
                .focused($focused).onSubmit(save).onChange(of: focused) { if !focused { save() } }
                .accessibilityLabel(L("Delay before this event, in milliseconds", "此動作前的延遲（毫秒）"))
            Text("ms").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { text = "\(milliseconds)" }.onChange(of: milliseconds) { text = "\(milliseconds)" }
    }
    private func save() {
        guard let v = Int(text) else { text = "\(milliseconds)"; return }
        let value = UInt32(min(max(v, 0), 65535))
        text = "\(value)"
        if value != milliseconds { commit(value) }
    }
}

@MainActor @Observable final class MacroRecorder {
    private(set) var isRecording = false
    private(set) var events: [InputEvent] = []
    private(set) var warning: String?
    var fixedDelay = false
    var delay: UInt32 = 50
    private var held: [KeyNames.Code] = []
    private var last: TimeInterval?
    private var pending: [InputEvent]?
    private let monitor = KeyMonitor()

    func start() {
        events = []; held = []; last = nil; warning = nil; isRecording = true
        monitor.start({ [weak self] in self?.receive($0) }, interrupted: { [weak self] in self?.stop() })
    }
    func receive(_ stroke: KeyCapture.Stroke) {
        guard isRecording else { return }
        guard stroke.known else { warning = L("The mouse can't send that key, so it was skipped.", "滑鼠無法送出該按鍵，已略過。"); return }
        if stroke.down { guard !held.contains(stroke.code) else { return }; held.append(stroke.code) }
        else { guard let i = held.firstIndex(of: stroke.code) else { return }; held.remove(at: i) }
        let elapsed = last.map { min(max((stroke.time - $0) * 1000, 0), 65535) } ?? 0
        last = stroke.time
        events.append(.init(type: stroke.code.type, down: stroke.down, delay: fixedDelay ? delay : UInt32(elapsed.rounded()), value: stroke.code.value))
        if events.count + held.count >= MacroFile.maxEvents { // leave room to release what is held
            stop(); warning = L("Stopped at the 70-event limit.", "已達 70 個動作上限，自動停止。")
        }
    }
    func stop() {
        guard isRecording else { return }
        monitor.stop()
        for code in held.reversed() { events.append(.init(type: code.type, down: false, delay: delay, value: code.value)) }
        held = []; isRecording = false
        if !events.isEmpty { pending = events }
    }
    func takeResult() -> [InputEvent]? { defer { pending = nil }; return pending }
}

/// Records mouse buttons only inside this pad, so the rest of the window still works.
private struct ClickPad: NSViewRepresentable {
    let receive: (KeyCapture.Stroke) -> Void
    func makeNSView(context: Context) -> Pad { Pad() }
    func updateNSView(_ view: Pad, context: Context) { view.receive = receive }
    final class Pad: NSView {
        var receive: ((KeyCapture.Stroke) -> Void)?
        private func send(_ event: NSEvent, _ down: Bool) {
            guard event.buttonNumber < 5 else { return }
            receive?(.init(code: .init(type: InputEvent.Kind.mouse, value: 1 << event.buttonNumber), down: down, time: event.timestamp, known: true))
        }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with e: NSEvent) { send(e, true) }
        override func mouseUp(with e: NSEvent) { send(e, false) }
        override func rightMouseDown(with e: NSEvent) { send(e, true) }
        override func rightMouseUp(with e: NSEvent) { send(e, false) }
        override func otherMouseDown(with e: NSEvent) { send(e, true) }
        override func otherMouseUp(with e: NSEvent) { send(e, false) }
    }
}
