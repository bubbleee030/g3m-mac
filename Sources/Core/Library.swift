import Foundation

struct SavedMacro: Identifiable, Equatable { let id: UUID; var file: MacroFile }

struct ProfileEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var isDefault = false
}

/// Profiles and macros on this Mac, in the same file formats as the Windows app.
struct Library {
    let root: URL
    private var profilesFolder: URL { root.appending(path: "Mouse Profiles") }
    private var macrosFolder: URL { root.appending(path: "Macros") }
    private struct Index: Codable { var entries: [ProfileEntry]; var current: UUID? }

    init(root: URL = .applicationSupportDirectory.appending(path: "G3M for Mac")) throws {
        self.root = root
        for folder in [profilesFolder, macrosFolder] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    }
    private func profileURL(_ id: UUID) -> URL { profilesFolder.appending(path: "\(id.uuidString).json") }
    private func macroURL(_ id: UUID) -> URL { macrosFolder.appending(path: "\(id.uuidString).mac") }

    func loadIndex() throws -> ([ProfileEntry], UUID?) {
        let url = profilesFolder.appending(path: "index.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return ([], nil) }
        let index = try JSONDecoder().decode(Index.self, from: Data(contentsOf: url))
        return (index.entries, index.current)
    }
    func saveIndex(_ entries: [ProfileEntry], current: UUID?) throws {
        try JSONEncoder().encode(Index(entries: entries, current: current)).write(to: profilesFolder.appending(path: "index.json"), options: .atomic)
    }
    func profile(_ id: UUID) throws -> MouseState { try ProfileCodec.decode(Data(contentsOf: profileURL(id))) }
    func saveProfile(_ id: UUID, _ state: MouseState) throws { try ProfileCodec.encode(state).write(to: profileURL(id), options: .atomic) }
    func deleteProfile(_ id: UUID) throws { try FileManager.default.trashItem(at: profileURL(id), resultingItemURL: nil) }

    func loadMacros() -> [SavedMacro] {
        let files = (try? FileManager.default.contentsOfDirectory(at: macrosFolder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { url in
            guard url.pathExtension == "mac", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
                  let data = try? Data(contentsOf: url), let file = try? MacroFile.decode(data) else { return nil }
            return SavedMacro(id: id, file: file)
        }.sorted { $0.file.title.localizedStandardCompare($1.file.title) == .orderedAscending }
    }
    func saveMacro(_ macro: SavedMacro) throws { try macro.file.encoded().write(to: macroURL(macro.id), options: .atomic) }
    func deleteMacro(_ id: UUID) throws { try FileManager.default.trashItem(at: macroURL(id), resultingItemURL: nil) }
}
