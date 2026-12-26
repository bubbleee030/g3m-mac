import SwiftUI
import IOKit.hid

enum Page: String, CaseIterable, Identifiable {
    case buttons, dpi, performance, macros, mouse
    var id: String { rawValue }
    var title: String {
        switch self {
        case .buttons: return L("Buttons", "按鍵")
        case .dpi: return "DPI"
        case .performance: return L("Performance", "效能")
        case .macros: return L("Macros", "巨集")
        case .mouse: return L("Mouse", "滑鼠")
        }
    }
    var icon: String {
        switch self {
        case .buttons: return "computermouse"
        case .dpi: return "scope"
        case .performance: return "speedometer"
        case .macros: return "list.bullet.rectangle"
        case .mouse: return "info.circle"
        }
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var model
    private var page: Page { model.page }

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { page }, set: { if let new = $0 { model.page = new } })) {
                ForEach(Page.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
        } detail: {
            VStack(spacing: 0) {
                if model.isOffline { OfflineBar() }
                Group {
                if model.isReady || page == .macros {
                    switch page {
                    case .buttons: ButtonsPage()
                    case .dpi: DPIPage()
                    case .performance: PerformancePage()
                    case .macros: MacroPage()
                    case .mouse: MousePage()
                    }
                } else { ConnectionView() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(page.title)
            .navigationSubtitle(status)
            .toolbar {
                ToolbarItem(placement: .primaryAction) { ProfileMenu() }
            }
        }
        .id(model.language)
        .frame(minWidth: 900, minHeight: 600)
        .modifier(ProfileDialogs())
        .alert(L("Couldn’t Complete That", "無法完成"),
               isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button(L("OK", "好")) {}
        } message: { Text(model.notice ?? "") }
    }
    private var status: String {
        if model.isOffline {
            let waiting = model.isPending ? L(" · Changes waiting", " · 有變更待傳送") : ""
            switch model.phase {
            case .bluetooth: return "G3M Pro · " + L("Bluetooth", "藍牙") + (model.info.battery.map { " · \($0)%" } ?? "") + waiting
            case .asleep: return "G3M Pro · " + L("Asleep", "休眠中") + waiting
            default: return L("Not connected", "未連線") + waiting
            }
        }
        guard model.isReady else { return L("Not connected", "未連線") }
        if model.isSaving { return L("Saving to the mouse…", "正在寫入滑鼠…") }
        let route = model.connection == .wiredUSB ? "USB" : "2.4 GHz"
        return model.info.battery.map { "G3M Pro · \(route) · \($0)%" } ?? "G3M Pro · \(route)"
    }
}

/// Shown while settings can be edited but not sent.
private struct OfflineBar: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(spacing: 0) {
            Label(text, systemImage: icon).font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 9)
            Divider()
        }
        .background(.bar)
    }
    private var icon: String {
        switch model.phase { case .bluetooth: return "antenna.radiowaves.left.and.right"; case .asleep: return "moon.zzz"; default: return "cable.connector" }
    }
    private var text: String {
        switch (model.phase, model.isPending) {
        case (.bluetooth, false): return L("You can edit here. The mouse gets changes when you switch it to 2.4 GHz or plug in the cable.", "可以先在這裡編輯。切換至 2.4 GHz 或接上 USB 線後，變更會傳送到滑鼠。")
        case (.bluetooth, true): return L("Changes saved. Switch the mouse to 2.4 GHz or plug in the cable to send them.", "變更已儲存。將滑鼠切換至 2.4 GHz 或接上 USB 線即可傳送。")
        case (.asleep, false): return L("The mouse is asleep. Move it to wake it.", "滑鼠休眠中，移動一下即可喚醒。")
        case (.asleep, true): return L("Changes saved. Move the mouse to wake it and send them.", "變更已儲存。移動滑鼠喚醒後即會傳送。")
        case (_, false): return L("The mouse isn’t connected. You can still edit; it gets changes when it’s back.", "滑鼠未連線。仍可編輯，重新連線後會傳送變更。")
        case (_, true): return L("Changes saved. Connect the mouse by cable or 2.4 GHz to send them.", "變更已儲存。以 USB 線或 2.4 GHz 連接滑鼠即可傳送。")
        }
    }
}

struct ConnectionView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        switch model.phase {
        case .needsPermission:
            ContentUnavailableView {
                Label(L("Allow Input Monitoring", "允許輸入監控"), systemImage: "lock.shield")
            } description: {
                Text(L("macOS requires this before an app can change mouse settings. Turn on G3M for Mac in Privacy & Security, then reopen the app.",
                       "macOS 要求此權限才能變更滑鼠設定。請在「隱私權與安全性」開啟 G3M for Mac，再重新開啟本程式。"))
            } actions: {
                Button(L("Open System Settings", "開啟系統設定")) {
                    IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
                }.buttonStyle(.borderedProminent)
            }
        case .asleep:
            ContentUnavailableView(L("Mouse Is Asleep", "滑鼠休眠中"), systemImage: "moon.zzz",
                description: Text(L("Move the mouse to wake it. Check that its switch is set to 2.4 GHz.", "移動滑鼠即可喚醒，並確認開關位於 2.4 GHz。")))
        case .failed(let message):
            ContentUnavailableView(L("Can’t Read the Mouse", "無法讀取滑鼠"), systemImage: "exclamationmark.triangle", description: Text(message))
        case .connecting, .ready:
            ProgressView(L("Reading mouse settings…", "正在讀取滑鼠設定…"))
        case .disconnected, .bluetooth:
            ContentUnavailableView(L("Connect Your G3M Pro", "請連接 G3M Pro"), systemImage: "cable.connector",
                description: Text(L("Use the USB cable or the 2.4 GHz receiver the first time, so the app can read its settings.", "第一次請使用 USB 線或 2.4 GHz 接收器，讓程式讀取滑鼠設定。")))
        }
    }
}
