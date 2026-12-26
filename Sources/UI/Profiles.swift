import SwiftUI

/// The dialogs a profile command can open. Shared by the toolbar and the menu bar.
enum ProfilePrompt: Identifiable, Equatable {
    case new, rename, reset, delete
    var id: Self { self }
}

/// The same commands appear in the toolbar menu and in the menu bar.
struct ProfileCommands: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let locked = !model.isReady || model.isSaving
        let isDefault = model.profile?.isDefault ?? true
        Section {
            ForEach(model.profiles) { profile in
                Toggle(profile.name, isOn: Binding(get: { profile.id == model.currentProfile }, set: { _ in model.selectProfile(profile.id) })).disabled(locked)
            }
        }
        Section {
            Button(L("New Profile…", "新增設定檔…")) { model.prompt = .new }.disabled(locked)
            Button(L("Rename…", "重新命名…")) { model.prompt = .rename }.disabled(isDefault)
            Button(L("Reset to Factory Values…", "還原為原廠數值…")) { model.prompt = .reset }.disabled(locked)
            Button(L("Delete…", "刪除…")) { model.prompt = .delete }.disabled(locked || isDefault)
        }
        Section {
            Button(L("Import…", "匯入…")) { if let url = FilePanel.open(["json"]) { model.importProfile(url) } }
            Button(L("Export…", "匯出…")) { if let url = FilePanel.save(name: model.profileName, extension: "json") { model.exportProfile(to: url) } }.disabled(!model.isReady)
        }
    }
}

struct ProfileMenu: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Menu { ProfileCommands() } label: { Label(model.profileName, systemImage: "square.stack").labelStyle(.titleAndIcon) }
            .help(L("Switch or manage profiles", "切換或管理設定檔"))
    }
}

struct ProfileDialogs: ViewModifier {
    @Environment(AppModel.self) private var model
    private func shows(_ prompt: ProfilePrompt) -> Binding<Bool> {
        Binding(get: { model.prompt == prompt }, set: { if !$0, model.prompt == prompt { model.prompt = nil } })
    }
    func body(content: Content) -> some View {
        content
            .sheet(isPresented: shows(.new)) {
                NameSheet(title: L("New Profile", "新增設定檔"), detail: L("Starts with the current settings.", "以目前的設定為起點。"), name: "") { model.addProfile(named: $0) }
            }
            .sheet(isPresented: shows(.rename)) {
                NameSheet(title: L("Rename Profile", "重新命名設定檔"), detail: nil, name: model.profileName) { if let id = model.currentProfile { model.renameProfile(id, to: $0) } }
            }
            .confirmationDialog(L("Reset “\(model.profileName)” to factory values?", "將「\(model.profileName)」還原為原廠數值？"), isPresented: shows(.reset)) {
                Button(L("Reset Profile", "還原設定檔"), role: .destructive) { model.resetProfile() }
            } message: { Text(L("Buttons, DPI, and performance settings in this profile are replaced.", "此設定檔的按鍵、DPI 與效能設定都會被取代。")) }
            .confirmationDialog(L("Delete “\(model.profileName)”?", "刪除「\(model.profileName)」？"), isPresented: shows(.delete)) {
                Button(L("Delete Profile", "刪除設定檔"), role: .destructive) { if let id = model.currentProfile { model.deleteProfile(id) } }
            } message: { Text(L("The mouse switches to the default profile.", "滑鼠會切換至預設設定檔。")) }
    }
}

private struct NameSheet: View {
    let title: String
    let detail: String?
    @State var name: String
    let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            if let detail { Text(detail).foregroundStyle(.secondary) }
            TextField(L("Name", "名稱"), text: $name).textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button(L("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("Save", "儲存")) { done(trimmed); dismiss() }.keyboardShortcut(.defaultAction).disabled(trimmed.isEmpty)
            }
            .padding(.top, 6)
        }
        .padding(20).frame(width: 340)
    }
}
