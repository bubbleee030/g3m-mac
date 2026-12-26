import SwiftUI

struct MousePage: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false
    var body: some View {
        Form {
            Section(L("Power", "電源")) {
                if let battery = model.info.battery {
                    LabeledContent(L("Battery", "電量"), value: model.info.charging ? L("\(battery)%, charging", "\(battery)%，充電中") : "\(battery)%")
                }
                Picker(L("Sleep after", "閒置多久後休眠"), selection: model.binding(.idleSleep)) {
                    ForEach(Choices.idleSleep, id: \.0) { Text(Choices.duration($1)).tag($0) }
                }
            }
            Section(L("Wireless", "無線")) {
                Toggle(isOn: Binding(get: { model.info.longRange ?? false }, set: { model.setLongRange($0) })) {
                    Text(L("Long-distance mode", "遠距離模式"))
                    Text(L("A stronger 2.4 GHz signal that uses more battery.", "增強 2.4 GHz 訊號，較耗電。"))
                }
                .disabled(model.info.longRange == nil || model.isSaving || !model.isOnline)
            }
            Section(L("About", "關於")) {
                LabeledContent(L("Mouse firmware", "滑鼠韌體"), value: model.info.firmware ?? "—")
                if model.connection == .wirelessReceiver { LabeledContent(L("Receiver firmware", "接收器韌體"), value: model.info.receiver ?? "—") }
                LabeledContent(L("Pointer speed and scrolling", "指標速度與捲動")) {
                    Button(L("Mouse Settings…", "滑鼠設定…")) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Mouse-Settings.extension")!) }
                }
                LabeledContent(L("Manufacturer support", "原廠支援")) {
                    Link("edifier.com", destination: URL(string: "https://www.edifier.com/product/support-789.html")!)
                }
            }
            Section {
                LabeledContent {
                    Button(L("Erase and Reset…", "清除並重置…"), role: .destructive) { confirmReset = true }.disabled(model.isSaving || !model.isOnline)
                } label: {
                    Text(L("Factory settings", "出廠設定"))
                    Text(L("Profiles and macros saved on this Mac are kept.", "儲存在 Mac 上的設定檔與巨集會保留。"))
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(L("Erase the mouse and restore factory settings?", "要清除滑鼠並恢復出廠設定嗎？"), isPresented: $confirmReset) {
            Button(L("Erase and Reset", "清除並重置"), role: .destructive) { model.factoryReset() }
        } message: { Text(L("Every setting, shortcut, and macro stored on the mouse is erased. You can’t undo this.", "滑鼠內的所有設定、快捷鍵與巨集都會清除，且無法復原。")) }
    }
}

/// App settings (⌘,). Mouse settings live in the main window.
struct SettingsPage: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        @Bindable var model = model
        Form {
            Picker(L("Language", "語言"), selection: $model.language) {
                Text(L("Same as Mac", "與 Mac 相同")).tag("system"); Text(verbatim: "English").tag("en"); Text(verbatim: "繁體中文").tag("zh")
            }
        }
        .formStyle(.grouped).frame(width: 380).fixedSize(horizontal: false, vertical: true)
    }
}
