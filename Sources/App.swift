import SwiftUI

@main struct G3MApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    var body: some Scene {
        Window("G3M for Mac", id: "main") { MainView().environment(AppDelegate.model) }
            .defaultSize(width: 1040, height: 680)
            .commands {
                SidebarCommands()
                CommandGroup(before: .sidebar) {
                    ForEach(Array(Page.allCases.enumerated()), id: \.offset) { i, page in
                        Button(page.title) { AppDelegate.model.page = page }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                    }
                    Divider()
                }
                CommandGroup(replacing: .newItem) {
                    Button(L("New Macro", "新增巨集")) { AppDelegate.model.newMacro() }.keyboardShortcut("n")
                    Button(L("Import Macro…", "匯入巨集…")) { AppDelegate.model.importMacro() }
                }
                CommandGroup(replacing: .saveItem) {
                    Button(L("Close", "關閉")) { NSApp.keyWindow?.performClose(nil) }.keyboardShortcut("w")
                    Button(L("Save Macro", "儲存巨集")) { AppDelegate.model.saveSelectedMacro() }
                        .keyboardShortcut("s").disabled(!AppDelegate.model.canSaveMacro)
                    Divider()
                    Group {
                        Button(L("Duplicate Macro", "複製巨集")) { if let m = AppDelegate.model.shownMacro { AppDelegate.model.duplicateMacro(m) } }
                        Button(L("Export Macro…", "匯出巨集…")) { if let m = AppDelegate.model.shownMacro { AppDelegate.model.exportMacro(m) } }
                        Button(L("Delete Macro…", "刪除巨集…")) { AppDelegate.model.deletingMacro = AppDelegate.model.shownMacro }
                    }
                    .disabled(AppDelegate.model.shownMacro == nil)
                }
                CommandMenu(L("Profile", "設定檔")) { ProfileCommands().environment(AppDelegate.model) }
            }
        Settings { SettingsPage().environment(AppDelegate.model) }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    static let model = AppModel()
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let model = Self.model
        if model.isSaving { // finish writing first, so the mouse is never left half changed
            Task {
                while model.isSaving { try? await Task.sleep(for: .milliseconds(50)) }
                sender.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
        guard model.hasUnsavedMacros else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = L("Some macros have unsaved changes", "有巨集尚未儲存")
        alert.addButton(withTitle: L("Go Back", "返回")); alert.addButton(withTitle: L("Quit Without Saving", "不儲存並結束"))
        return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }
}
