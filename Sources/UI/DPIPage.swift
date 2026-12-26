import SwiftUI

struct DPIPage: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section {
                ForEach(0..<model.state.stageCount, id: \.self) { StageRow(stage: $0) }
            } header: {
                Text(L("Stages", "段位"))
            } footer: {
                HStack {
                    Text(L("Click a number to switch to that stage.", "點選編號即可切換至該段位。")).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Add Stage", "新增段位")) { model.edit { $0.addStage() } }.disabled(model.state.stageCount >= MouseState.maxStages)
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct PerformancePage: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section(L("Response", "反應")) {
                Picker(L("Polling rate", "回報率"), selection: model.binding(.pollingRate)) {
                    ForEach(Choices.polling, id: \.0) { Text(verbatim: "\($1) Hz").tag($0) }
                }
                .pickerStyle(.segmented)
                toggle(L("Motion Sync", "移動同步"), L("Lines up sensor readings with each report.", "讓感測器讀取與回報同步。"), .motionSync)
            }
            Section(L("Tracking", "追蹤")) {
                Picker(selection: model.binding(.liftOff)) { Text(verbatim: "1 mm").tag(UInt8(1)); Text(verbatim: "2 mm").tag(UInt8(2)) } label: {
                    Text(L("Lift-off distance", "靜默高度"))
                    Text(L("How far you lift the mouse before tracking stops.", "滑鼠抬起多高後停止追蹤。"))
                }
                .pickerStyle(.segmented)
                toggle(L("Linear correction", "直線修正"), L("Straightens nearly straight movements.", "將接近直線的移動修正為直線。"), .angleSnap)
                toggle(L("Ripple control", "波紋控制"), L("Smooths jitter at high DPI.", "減少高 DPI 時的抖動。"), .ripple)
            }
            Section(L("Sensor Sleep", "感測器休眠")) {
                Toggle(L("Custom sleep time", "自訂休眠時間"), isOn: model.toggle(.customSensorSleep))
                if model.state[.customSensorSleep] == 1 {
                    Picker(L("Sensor sleeps after", "感測器閒置多久後休眠"), selection: model.binding(.sensorSleep)) {
                        ForEach(Choices.sensorSleep, id: \.0) { Text(Choices.duration($1)).tag($0) }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
    private func toggle(_ title: String, _ detail: String, _ field: MouseState.Field) -> some View {
        Toggle(isOn: model.toggle(field)) { Text(title); Text(detail) }
    }
}

private struct StageRow: View {
    let stage: Int
    @Environment(AppModel.self) private var model
    @State private var position = 0.0 // 0...1 on a log scale, so low DPI values are easy to hit
    @State private var text = ""
    @State private var dragging = false
    @FocusState private var typing: Bool

    private var stored: Int { model.state.dpi(stage) }
    private var isActive: Bool { Int(model.state[.currentStage]) == stage }
    private static let ratio = Double(G3MDPI.range.upperBound) / Double(G3MDPI.range.lowerBound)
    private static func value(_ p: Double) -> Int { G3MDPI.rounded(Int(Double(G3MDPI.range.lowerBound) * pow(ratio, p))) }
    private static func position(_ v: Int) -> Double { log(Double(v) / Double(G3MDPI.range.lowerBound)) / log(ratio) }

    private var color: Binding<Color> {
        Binding {
            let c = model.state.color(stage).map { Double($0) / 255 }
            return Color(.sRGB, red: c[0], green: c[1], blue: c[2])
        } set: { new in
            guard let c = NSColor(new).usingColorSpace(.sRGB) else { return }
            let rgb = [c.redComponent, c.greenComponent, c.blueComponent].map { UInt8(min(max($0, 0), 1) * 255 + 0.5) }
            model.edit { $0.setColor(stage, rgb) }
        }
    }
    var body: some View {
        HStack(spacing: 14) {
            Button { model.edit { $0[.currentStage] = UInt8(stage) } } label: {
                Text("\(stage + 1)").fontWeight(.semibold).frame(width: 28, height: 28)
                    .foregroundStyle(isActive ? Color.white : .primary)
                    .background(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Use stage \(stage + 1)", "使用第 \(stage + 1) 段")).accessibilityAddTraits(isActive ? .isSelected : [])
            Slider(value: $position, in: 0...1) { editing in
                dragging = editing
                if !editing { commit(Self.value(position)) }
            }
            .labelsHidden().accessibilityLabel(L("Stage \(stage + 1) DPI", "第 \(stage + 1) 段 DPI"))
            TextField("", text: $text).labelsHidden().accessibilityLabel(L("Stage \(stage + 1) DPI", "第 \(stage + 1) 段 DPI")).textFieldStyle(.roundedBorder).frame(width: 74)
                .multilineTextAlignment(.trailing).monospacedDigit().focused($typing)
                .onSubmit(commitText)
            ColorPicker(L("Stage color", "段位顏色"), selection: color, supportsOpacity: false).labelsHidden()
            Button { model.edit { $0.removeStage(stage) } } label: { Image(systemName: "minus.circle").frame(width: 24, height: 24).contentShape(.rect) }
                .buttonStyle(.borderless).foregroundStyle(.secondary).disabled(model.state.stageCount <= 1)
                .help(L("Remove Stage", "移除段位")).accessibilityLabel(L("Remove stage \(stage + 1)", "移除第 \(stage + 1) 段"))
        }
        .padding(.vertical, 2)
        .onAppear(perform: show)
        .onChange(of: stored) { show() }
        .onChange(of: position) { if dragging { text = "\(Self.value(position))" } }
        .onChange(of: typing) { if !typing { commitText() } }
    }
    private func show() { position = Self.position(stored); text = "\(stored)" }
    private func commitText() { if let v = Int(text) { commit(G3MDPI.rounded(v)) } else { show() } }
    private func commit(_ value: Int) {
        if value != stored { model.edit { $0.setDPI(stage, value) } }
        show()
    }
}
