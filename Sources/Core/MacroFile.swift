import Foundation

/// A macro in the Windows app's `.mac` JSON layout. `nameLenth` is the vendor's own spelling.
struct MacroFile: Codable, Equatable, Sendable {
    static let maxEvents = 70, maxNameBytes = 30
    var nameLenth: UInt8
    var contextCount: UInt8
    var PlayType: Int32
    private var name: [UInt8]
    private var context: [InputEvent]

    init(title: String, events: [InputEvent] = [], playType: Int32 = 1) {
        nameLenth = 0; contextCount = 0; PlayType = playType; name = []; context = []
        self.title = title; self.events = events
    }
    var nameBytes: [UInt8] { Array(name.prefix(Int(nameLenth))) }
    var title: String {
        get { String(decoding: nameBytes, as: UTF8.self) }
        set {
            var text = newValue.filter { !$0.isNewline }
            while text.utf8.count > Self.maxNameBytes { text.removeLast() } // never split a character
            name = Array(text.utf8); nameLenth = UInt8(name.count)
        }
    }
    var events: [InputEvent] {
        get { Array(context.prefix(Int(contextCount))) }
        set {
            let kept = Array(newValue.prefix(Self.maxEvents))
            contextCount = UInt8(kept.count)
            context = kept + Array(repeating: .init(type: 0, keyState: 0, delay: 0, value_0: 0, value_1: 0), count: Self.maxEvents - kept.count)
        }
    }
    static func decode(_ data: Data) throws -> MacroFile {
        guard data.count <= 1_048_576, let file = try? JSONDecoder().decode(MacroFile.self, from: data.droppingBOM),
              file.nameLenth <= maxNameBytes, file.name.count >= file.nameLenth,
              file.contextCount <= maxEvents, file.context.count >= maxEvents else {
            throw G3MError.message(L("This is not a valid .mac macro file.", "這不是有效的 .mac 巨集檔。"))
        }
        return file
    }
    func encoded() throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(self)
    }

    // MARK: On-mouse record: name length, name, count at 0x1F, 5 bytes per event, checksum.
    static let slotSize = 0x180, countOffset = 0x1F, eventsOffset = 0x20
    static func recordLength(count: Int) -> Int { 33 + 5*count }

    func deviceRecord() throws -> [UInt8] {
        guard !nameBytes.isEmpty else { throw G3MError.message(L("Give the macro a name first.", "請先為巨集命名。")) }
        guard events.count >= 2 else { throw G3MError.message(L("A macro needs at least two events, for example a key press and its release.", "巨集至少需要兩個動作，例如按下與放開。")) }
        var raw = [UInt8](repeating: 0xFF, count: Self.eventsOffset)
        raw[0] = nameLenth; raw.replaceSubrange(1..<1 + nameBytes.count, with: nameBytes)
        raw[Self.countOffset] = contextCount
        for event in events {
            guard event.delay <= 0xFFFF else { throw G3MError.message(L("Delays can be at most 65,535 ms.", "延遲最多 65,535 毫秒。")) }
            raw += try event.packed + [UInt8(event.delay >> 8), UInt8(event.delay & 0xFF)]
        }
        return raw + [USBEnvelope.checksum(raw[Self.countOffset...])]
    }
    static func fromDevice(_ raw: [UInt8], playType: UInt8) -> MacroFile? {
        guard raw.count > eventsOffset else { return nil }
        let count = Int(raw[countOffset]), nameLength = Int(raw[0])
        guard (2...maxEvents).contains(count), (1...maxNameBytes).contains(nameLength), raw.count >= recordLength(count: count) else { return nil }
        let end = eventsOffset + 5*count
        guard USBEnvelope.checksum(raw[countOffset..<end]) == raw[end] else { return nil }
        var file = MacroFile(title: "", playType: Int32(playType))
        file.name = Array(raw[1...nameLength]); file.nameLenth = raw[0]
        file.events = (0..<count).map { i in
            let at = eventsOffset + 5*i
            return .unpack(raw[at..<at+3], delay: UInt32(raw[at+3]) << 8 | UInt32(raw[at+4]))
        }
        return file
    }
}

extension Data {
    var droppingBOM: Data { starts(with: [0xEF, 0xBB, 0xBF]) ? Data(dropFirst(3)) : self }
}
