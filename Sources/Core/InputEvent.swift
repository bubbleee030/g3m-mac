import Foundation

enum G3MError: LocalizedError {
    case message(String)
    var errorDescription: String? { switch self { case .message(let text): return text } }
}

/// One press or release, in the code space shared by shortcuts and macros.
struct InputEvent: Codable, Equatable, Hashable, Sendable {
    enum Kind { static let modifier: UInt8 = 0, key: UInt8 = 1, media: UInt8 = 2, mouse: UInt8 = 4 }
    var type: UInt8
    var keyState: UInt8 // 0 down, 1 up
    var delay: UInt32   // milliseconds before the event
    var value_0: UInt8
    var value_1: UInt8

    init(type: UInt8, down: Bool, delay: UInt32 = 0, value: UInt16) {
        self.type = type; keyState = down ? 0 : 1; self.delay = delay
        value_0 = UInt8(value & 0xFF); value_1 = UInt8(value >> 8)
    }
    init(type: UInt8, keyState: UInt8, delay: UInt32, value_0: UInt8, value_1: UInt8) {
        self.type = type; self.keyState = keyState; self.delay = delay; self.value_0 = value_0; self.value_1 = value_1
    }
    var isDown: Bool { keyState == 0 }
    var value: UInt16 { UInt16(value_0) | UInt16(value_1) << 8 }
    var label: String { KeyNames.label(type: type, value: value) }

    var packed: [UInt8] {
        get throws {
            guard type <= 15, keyState <= 2 else { throw G3MError.message(L("This file contains an event the mouse cannot store.", "檔案含有滑鼠無法儲存的動作。")) }
            return [type | (keyState == 0 ? 0x80 : keyState == 1 ? 0x40 : 0), value_0, value_1]
        }
    }
    static func unpack(_ b: ArraySlice<UInt8>, delay: UInt32) -> InputEvent {
        let i = b.startIndex, flags = b[i] & 0xC0
        return .init(type: b[i] & 0x0F, keyState: flags == 0x80 ? 0 : flags == 0x40 ? 1 : 2, delay: delay, value_0: b[i+1], value_1: b[i+2])
    }
}

enum ShortcutRecord {
    static let limit = 6
    /// Press in order, then release in reverse.
    static func events(for keys: [KeyNames.Code]) -> [InputEvent] {
        keys.map { .init(type: $0.type, down: true, value: $0.value) }
            + keys.reversed().map { .init(type: $0.type, down: false, value: $0.value) }
    }
    static func encode(_ events: [InputEvent]) throws -> [UInt8] {
        guard (2...limit).contains(events.count) else {
            throw G3MError.message(L("A shortcut can hold up to 3 keys. Use a macro for longer combinations.", "快捷鍵最多 3 個按鍵，更長的組合請改用巨集。"))
        }
        let body = try [UInt8(events.count)] + events.flatMap { try $0.packed }
        return body + [USBEnvelope.checksum(body)]
    }
    static func decode(_ raw: [UInt8]) -> [InputEvent]? {
        guard let n = raw.first.map(Int.init), (2...limit).contains(n), raw.count >= 3*n + 2,
              USBEnvelope.checksum(raw[0...3*n]) == raw[3*n + 1] else { return nil }
        return (0..<n).map { .unpack(raw[(1 + 3*$0)..<(4 + 3*$0)], delay: 0) }
    }
}
