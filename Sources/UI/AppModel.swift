import SwiftUI
import IOKit.hid

@MainActor @Observable final class AppModel {
    enum Phase: Equatable { case needsPermission, disconnected, connecting, asleep, bluetooth, ready, failed(String) }

    private(set) var phase = Phase.connecting
    private(set) var connection: MouseConnection?
    private(set) var state = ProfileCodec.factory
    private(set) var info = MouseLink.Info()
    private(set) var isSaving = false
    private(set) var profiles: [ProfileEntry] = []
    private(set) var currentProfile: UUID?
    private(set) var macros: [SavedMacro] = []
    /// Macro edits not saved yet, kept while switching pages.
    var drafts: [UUID: MacroFile] = [:]
    var hasUnsavedMacros: Bool { macros.contains { (drafts[$0.id] ?? $0.file) != $0.file } }
    var notice: String?
    var prompt: ProfilePrompt?
    var page = UserDefaults.standard.string(forKey: "page").flatMap(Page.init) ?? .buttons {
        didSet { UserDefaults.standard.set(page.rawValue, forKey: "page") }
    }
    var profile: ProfileEntry? { profiles.first { $0.id == currentProfile } }
    var language = UserDefaults.standard.string(forKey: Localized.key) ?? "system" {
        didSet { UserDefaults.standard.set(language, forKey: Localized.key) }
    }

    private let link = MouseLink()
    private var library: Library?
    /// What the mouse is known to hold. `state` runs ahead of it while a change is being written.
    private var stored: MouseState?
    private var deviceID: UInt64?
    private var lastInfo = Date.distantPast
    private let demo = CommandLine.arguments.contains("--demo")

    /// The mouse can be read and written right now.
    var isOnline: Bool { phase == .ready }
    /// No settings channel right now: edits go into the profile and reach the mouse on the next connection.
    var isOffline: Bool { currentProfile != nil && [.bluetooth, .asleep, .disconnected].contains(phase) }
    var isReady: Bool { isOnline || isOffline }
    /// The current profile has changes the mouse doesn't have yet. Kept across launches.
    private(set) var isPending = false {
        didSet { if !demo { UserDefaults.standard.set(isPending, forKey: "pending") } }
    }
    var profileName: String { profile?.name ?? "—" }

    init() {
        do {
            let library = try Library(root: demo ? .temporaryDirectory.appending(path: "G3M Demo") : .applicationSupportDirectory.appending(path: "G3M for Mac"))
            self.library = library
            (profiles, currentProfile) = try library.loadIndex()
            if !profiles.contains(where: \.isDefault) {
                let entry = ProfileEntry(name: L("Default", "預設"), isDefault: true)
                try library.saveProfile(entry.id, ProfileCodec.factory)
                profiles.insert(entry, at: 0)
                try library.saveIndex(profiles, current: currentProfile)
            }
            macros = library.loadMacros()
            if let currentProfile, let saved = try? library.profile(currentProfile) { state = state.applying(saved) }
            if !demo { isPending = UserDefaults.standard.bool(forKey: "pending") }
        } catch { notice = error.localizedDescription }
        if demo { startDemo() } else { Task { await watch() } }
    }

    private func report(_ body: () throws -> Void) { do { try body() } catch { notice = error.localizedDescription } }

    // MARK: Connection

    private func watch() async {
        while !Task.isCancelled {
            await tick()
            try? await Task.sleep(for: .seconds(2))
        }
    }
    private func tick() async {
        guard !isSaving else { return }
        guard IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted else { phase = .needsPermission; return }
        let found = MouseLink.find()
        if found?.1 != .wiredUSB, MouseLink.isOnBluetooth() { await showBluetooth(); return }
        guard let (device, route) = found else { phase = .disconnected; connection = nil; deviceID = nil; stored = nil; return }
        if phase != .ready || device.id != deviceID { await load(device.id, route); return }
        guard NSApp.isActive else { return }
        // Follow DPI changes made with the button on the mouse. Over 2.4 GHz this would keep it awake, so only on cable.
        if route == .wiredUSB, let head = try? await link.run({ s, _, _ in try s.read(0, 10) }), !isSaving, var known = stored {
            known.header.replaceSubrange(0..<10, with: head)
            if known.isHeaderValid, known != stored { stored = known; state = known }
        }
        if Date().timeIntervalSince(lastInfo) > (route == .wiredUSB ? 30 : 300) { await refreshInfo() }
    }
    private func showBluetooth() async {
        let isNew = phase != .bluetooth
        phase = .bluetooth; connection = nil; deviceID = nil; stored = nil
        guard isNew || Date().timeIntervalSince(lastInfo) > 300 else { return }
        lastInfo = .now
        info.charging = false; info.longRange = nil
        info.battery = await MouseLink.bluetoothBattery()
    }
    private func load(_ id: UInt64, _ route: MouseConnection) async {
        if phase == .disconnected || phase == .needsPermission { phase = .connecting }
        do {
            let (state, info) = try await link.run { s, d, c in (try s.readState(), MouseLink.info(s, d, c)) }
            self.state = state; stored = state; self.info = info; lastInfo = .now
            connection = route; deviceID = id; phase = .ready
            if isPending, let currentProfile, let saved = try? library?.profile(currentProfile) {
                self.state = state.applying(saved) // edits made while the mouse was out of reach
                isSaving = true
                await sync()
            }
            adoptMouseContents()
        } catch { fail(error) }
    }
    private func fail(_ error: Error) {
        switch error as? MouseLink.Failure {
        case .disconnected: phase = .disconnected; stored = nil
        case .asleep: phase = .asleep
        case .noPermission: phase = .needsPermission
        default: phase = .failed(error.localizedDescription)
        }
    }
    func refreshInfo() async {
        lastInfo = .now
        if let fresh = try? await link.run({ s, d, c in MouseLink.info(s, d, c) }) { info = fresh }
    }
    /// First run: keep the user's current mouse settings as a profile, and list macros already on the mouse.
    private func adoptMouseContents() {
        report {
            if profiles.allSatisfy(\.isDefault) {
                let entry = ProfileEntry(name: L("My G3M Pro", "我的 G3M Pro"))
                try library?.saveProfile(entry.id, state)
                profiles.append(entry); currentProfile = entry.id
                try library?.saveIndex(profiles, current: currentProfile)
            }
            for macro in state.macros.values where !macros.contains(where: { $0.file.title == macro.title && $0.file.events == macro.events }) {
                let saved = SavedMacro(id: UUID(), file: macro)
                try library?.saveMacro(saved); macros.append(saved)
            }
        }
    }
    private func startDemo() {
        connection = .wiredUSB; phase = .ready; stored = state
        info = .init(battery: 82, charging: true, firmware: "v3.15", receiver: nil, longRange: false)
        adoptMouseContents()
    }

    // MARK: Editing

    /// Change the settings on screen, then write only the difference to the mouse.
    func edit(_ change: (inout MouseState) throws -> Void) {
        guard isReady else { return }
        let before = state
        report {
            var next = state
            try change(&next)
            guard next.hasLeftClick else {
                throw G3MError.message(L("Keep at least one button as Left click. Assign Left click to another button first.", "至少要保留一個左鍵。請先把左鍵指定到其他按鍵。"))
            }
            state = next
        }
        guard isOnline else {
            guard state != before else { return }
            report { if let currentProfile { try library?.saveProfile(currentProfile, state) }; isPending = true }
            return
        }
        guard state != stored, !isSaving else { return }
        isSaving = true
        Task { await sync() }
    }
    private func sync() async {
        defer { isSaving = false }
        do {
            try await Task.sleep(for: .milliseconds(250)) // gather quick changes such as colour dragging
            while let known = stored, known != state {
                let target = state
                let writes = try target.writes(from: known)
                if !demo { try await link.run { s, _, _ in for item in writes { try s.write(item) } } }
                stored = target
            }
            previousProfile = nil; isPending = false
            if let currentProfile { try library?.saveProfile(currentProfile, state) }
            finishDeleting()
        } catch let error as MouseLink.Failure where error.isOutOfReach {
            // Asleep, unplugged or switched to Bluetooth: keep the change and send it on the next connection.
            previousProfile = nil; isPending = true
            report { if let currentProfile { try library?.saveProfile(currentProfile, state) } }
            finishDeleting()
            deviceID = nil
            fail(error)
        } catch {
            deletingProfile = nil
            // The mouse never took the new profile: go back, so later edits aren't saved into it.
            if let previousProfile {
                currentProfile = previousProfile
                try? library?.saveIndex(profiles, current: previousProfile)
                self.previousProfile = nil
            }
            notice = error.localizedDescription
            deviceID = nil // read the real settings back on the next tick
            fail(error)
        }
    }
    func setLongRange(_ on: Bool) {
        perform { try MouseLink.setLongRange($0, on) }
    }
    func factoryReset() {
        perform { s in
            _ = try s.exchange(USBEnvelope.packet(USBEnvelope.Command.factoryReset), attempts: 1, timeout: 2)
            Thread.sleep(forTimeInterval: 1)
        }
    }
    private func perform(_ body: @escaping @Sendable (MouseSession) throws -> Void) {
        guard isOnline, !isSaving, !demo else { return }
        isSaving = true
        Task {
            do { try await link.run { s, _, _ in try body(s) } } catch { notice = error.localizedDescription }
            isSaving = false; deviceID = nil
            await tick()
        }
    }

    // MARK: Profiles

    @ObservationIgnored private var previousProfile: UUID?
    @ObservationIgnored private var deletingProfile: UUID?
    func selectProfile(_ id: UUID) {
        guard isReady, !isSaving else { return }
        report {
            guard let library else { return }
            let next = state.applying(try library.profile(id))
            guard next.hasLeftClick else { throw G3MError.message(L("This profile has no Left click button, so it can’t be used.", "此設定檔沒有任何左鍵，無法使用。")) }
            previousProfile = currentProfile
            currentProfile = id
            try library.saveIndex(profiles, current: id)
            edit { $0 = next }
            if !isSaving { previousProfile = nil }
        }
    }
    func addProfile(named name: String, contents: MouseState? = nil) {
        report {
            let entry = ProfileEntry(name: uniqueName(name))
            try library?.saveProfile(entry.id, contents ?? state)
            profiles.append(entry)
            if contents == nil { currentProfile = entry.id }
            try library?.saveIndex(profiles, current: currentProfile)
        }
    }
    func renameProfile(_ id: UUID, to name: String) {
        guard let i = profiles.firstIndex(where: { $0.id == id }), !profiles[i].isDefault, !name.isEmpty else { return }
        profiles[i].name = name
        report { try library?.saveIndex(profiles, current: currentProfile) }
    }
    /// The profile in use is deleted only once the mouse has switched to the default one.
    func deleteProfile(_ id: UUID) {
        guard let entry = profiles.first(where: { $0.id == id }), !entry.isDefault else { return }
        guard id == currentProfile else { removeProfile(id); return }
        guard let fallback = profiles.first(where: \.isDefault) else { return }
        deletingProfile = id
        selectProfile(fallback.id)
        if currentProfile == id { deletingProfile = nil } else if !isSaving { finishDeleting() }
    }
    private func finishDeleting() {
        if let deletingProfile { removeProfile(deletingProfile) }
        deletingProfile = nil
    }
    private func removeProfile(_ id: UUID) {
        report {
            try library?.deleteProfile(id)
            profiles.removeAll { $0.id == id }
            try library?.saveIndex(profiles, current: currentProfile)
        }
    }
    func resetProfile() { edit { $0 = $0.applying(ProfileCodec.factory) } }
    func importProfile(_ url: URL) {
        report { addProfile(named: url.deletingPathExtension().lastPathComponent, contents: ButtonActions.convertWindowsMedia(try ProfileCodec.decodeImport(Data(contentsOf: url)))) }
    }
    func exportProfile(to url: URL) { report { try ProfileCodec.encode(state).write(to: url, options: .atomic) } }
    private func uniqueName(_ name: String) -> String {
        var candidate = name, n = 2
        while profiles.contains(where: { $0.name == candidate }) { candidate = "\(name) \(n)"; n += 1 }
        return candidate
    }

    // MARK: Macros

    /// The macro shown on the Macros page, so menu commands can act on it.
    var selectedMacro: UUID?
    var deletingMacro: SavedMacro?
    /// What the menu bar's macro commands act on.
    var shownMacro: SavedMacro? { page == .macros ? macros.first { $0.id == selectedMacro } : nil }
    var canSaveMacro: Bool {
        guard page == .macros, let macro = macros.first(where: { $0.id == selectedMacro }), let draft = drafts[macro.id] else { return false }
        return draft != macro.file && !draft.title.isEmpty
    }
    func saveSelectedMacro() {
        if canSaveMacro, let id = selectedMacro, let draft = drafts[id] { saveMacro(id, draft) }
    }
    func newMacro() {
        let base = L("Macro", "巨集")
        let name = (1...).lazy.map { "\(base) \($0)" }.first { name in !self.macros.contains { $0.file.title == name } }!
        selectedMacro = addMacro(MacroFile(title: name)); page = .macros
    }
    func importMacro() {
        if let url = FilePanel.open(["mac"]), let id = importMacro(url) { selectedMacro = id; page = .macros }
    }
    func exportMacro(_ macro: SavedMacro) {
        let file = drafts[macro.id] ?? macro.file
        guard let url = FilePanel.save(name: file.title, extension: "mac") else { return }
        report { try file.encoded().write(to: url, options: .atomic) }
    }
    func duplicateMacro(_ macro: SavedMacro) {
        var copy = drafts[macro.id] ?? macro.file
        copy.title = L("Copy of ", "副本：") + copy.title
        selectedMacro = addMacro(copy)
    }

    @discardableResult func addMacro(_ file: MacroFile) -> UUID {
        let saved = SavedMacro(id: UUID(), file: file)
        report { try library?.saveMacro(saved); macros.append(saved) }
        return saved.id
    }
    func buttons(using macro: MacroFile) -> [Int] {
        (0..<MouseState.buttonCount).filter {
            state.binding($0).type == ButtonBinding.Kind.macro && state.macros[$0]?.title == macro.title && state.macros[$0]?.events == macro.events
        }
    }
    /// Saving also updates buttons that already run this macro.
    func saveMacro(_ id: UUID, _ file: MacroFile) {
        guard let i = macros.firstIndex(where: { $0.id == id }) else { return }
        let assigned = buttons(using: macros[i].file)
        report {
            if !assigned.isEmpty { _ = try file.deviceRecord() }
            macros[i].file = file
            try library?.saveMacro(macros[i])
            drafts[id] = nil
            if !assigned.isEmpty { edit { s in for b in assigned { try s.setMacro(b, file) } } }
        }
    }
    /// As on Windows, buttons that ran a deleted macro go back to their normal click.
    func deleteMacro(_ id: UUID) {
        guard let i = macros.firstIndex(where: { $0.id == id }) else { return }
        let assigned = buttons(using: macros[i].file)
        if !assigned.isEmpty {
            guard isReady else { notice = L("Connect the mouse first: this macro is still on a button.", "請先連接滑鼠：這個巨集仍指定在按鍵上。"); return }
            edit { s in for b in assigned { s.setBinding(b, ProfileCodec.factory.binding(b)) } }
        }
        report { try library?.deleteMacro(id); macros.remove(at: i); drafts[id] = nil
            if selectedMacro == id { selectedMacro = macros.isEmpty ? nil : macros[min(i, macros.count - 1)].id }
        }
    }
    func importMacro(_ url: URL) -> UUID? {
        do { return addMacro(try MacroFile.decode(Data(contentsOf: url))) } catch { notice = error.localizedDescription; return nil }
    }
}
