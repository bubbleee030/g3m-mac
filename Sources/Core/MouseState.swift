import Foundation

struct ButtonBinding: Equatable, Hashable, Sendable {
    enum Kind {
        static let off: UInt8 = 0, mouse: UInt8 = 1, dpi: UInt8 = 2, tilt: UInt8 = 3, fire: UInt8 = 4
        static let shortcut: UInt8 = 5, macro: UInt8 = 6, pollingSwitch: UInt8 = 7, media: UInt8 = 10, scroll: UInt8 = 11
    }
    var type: UInt8, param1: UInt8, param2: UInt8
    static let left = ButtonBinding(type: Kind.mouse, param1: 1, param2: 0)
}

/// Everything the app edits. `header` is the mouse's own 240-byte settings block.
struct MouseState: Equatable, Sendable {
    static let headerSize = 240, buttonCount = 5, stageSlots = 8, maxStages = 6
    static let shortcutBase = 0x100, shortcutSize = 0x20, macroBase = 0x300

    enum Field: Int, CaseIterable, Sendable {
        case pollingRate = 0x00, stageCount = 0x02, currentStage = 0x04, liftOff = 0x0A
        case motionSync = 0xAB, idleSleep = 0xAD, angleSnap = 0xAF, ripple = 0xB1
        case customSensorSleep = 0xB5, sensorSleep = 0xB7
    }
    var header: [UInt8]
    var shortcuts: [Int: [InputEvent]] = [:]
    var macros: [Int: MacroFile] = [:]

    subscript(field: Field) -> UInt8 {
        get { header[field.rawValue] }
        set { put(field.rawValue, [newValue]) }
    }
    mutating func put(_ offset: Int, _ values: [UInt8]) {
        header.replaceSubrange(offset..<offset + values.count + 1, with: values + [USBEnvelope.checksum(values)])
    }
    private func triple(_ offset: Int) -> [UInt8] { Array(header[offset..<offset + 3]) }

    var stageCount: Int { min(max(Int(self[.stageCount]), 1), Self.maxStages) }
    func dpi(_ stage: Int) -> Int { let r = triple(0x0C + 4*stage); return G3MDPI.dpi(low: r[0], extra: r[2]) }
    mutating func setDPI(_ stage: Int, _ value: Int) { put(0x0C + 4*stage, G3MDPI.record(for: value)) }
    func color(_ stage: Int) -> [UInt8] { triple(0x2C + 4*stage) }
    mutating func setColor(_ stage: Int, _ rgb: [UInt8]) { put(0x2C + 4*stage, rgb) }

    func binding(_ button: Int) -> ButtonBinding { let r = triple(0x60 + 4*button); return .init(type: r[0], param1: r[1], param2: r[2]) }
    mutating func setBinding(_ button: Int, _ b: ButtonBinding) { put(0x60 + 4*button, [b.type, b.param1, b.param2]) }
    mutating func setShortcut(_ button: Int, _ events: [InputEvent]) {
        shortcuts[button] = events
        setBinding(button, .init(type: ButtonBinding.Kind.shortcut, param1: 0, param2: 0))
    }
    mutating func setMacro(_ button: Int, _ macro: MacroFile) throws {
        guard let playType = UInt8(exactly: macro.PlayType), playType > 0 else {
            throw G3MError.message(L("Repeat count must be between 1 and 252.", "重複次數必須介於 1 到 252。"))
        }
        _ = try macro.deviceRecord()
        macros[button] = macro
        setBinding(button, .init(type: ButtonBinding.Kind.macro, param1: UInt8(button), param2: playType))
    }
    mutating func addStage() {
        guard stageCount < Self.maxStages else { return }
        self[.stageCount] = UInt8(stageCount + 1)
    }
    /// Later stages move up; the removed one parks in the first unused slot.
    mutating func removeStage(_ stage: Int) {
        let count = stageCount
        guard count > 1, stage < count else { return }
        let old = self
        for i in stage..<count {
            let from = i == count - 1 ? stage : i + 1
            setDPI(i, old.dpi(from)); setColor(i, old.color(from))
        }
        var current = Int(self[.currentStage])
        if current > stage || current == count - 1 { current = max(current - 1, 0) }
        self[.currentStage] = UInt8(current)
        self[.stageCount] = UInt8(count - 1)
    }
    /// Without a left click somewhere the Mac becomes awkward to use.
    var hasLeftClick: Bool {
        (0..<Self.buttonCount).contains { binding($0).type == ButtonBinding.Kind.mouse && binding($0).param1 == 1 }
    }

    // MARK: Writing

    struct Write: Equatable { let address: Int; let bytes: [UInt8] }

    /// Writes needed to turn `device` into this state. Contents go before the bindings that use them.
    func writes(from device: MouseState) throws -> [Write] {
        var list: [Write] = []
        for (button, events) in shortcuts.sorted(by: { $0.key < $1.key }) where device.shortcuts[button] != events {
            list.append(.init(address: Self.shortcutBase + Self.shortcutSize*button, bytes: try ShortcutRecord.encode(events)))
        }
        for (button, macro) in macros.sorted(by: { $0.key < $1.key }) {
            let record = try macro.deviceRecord()
            if let old = device.macros[button], (try? old.deviceRecord()) == record { continue }
            list.append(.init(address: Self.macroBase + MacroFile.slotSize*button, bytes: record))
        }
        func add(_ offset: Int, _ length: Int) {
            let mine = Array(header[offset..<offset + length])
            if mine != Array(device.header[offset..<offset + length]) { list.append(.init(address: offset, bytes: mine)) }
        }
        for i in 0..<Self.stageSlots { add(0x0C + 4*i, 4); add(0x2C + 4*i, 4) }
        // The selected stage must stay inside the stage count at every step.
        let growing = self[.stageCount] >= device[.stageCount]
        for field in growing ? [Field.stageCount, .currentStage] : [.currentStage, .stageCount] { add(field.rawValue, 2) }
        for field in Field.allCases where field != .stageCount && field != .currentStage { add(field.rawValue, 2) }
        for i in 0..<16 { add(0x60 + 4*i, 4) }
        return list
    }

    /// Take the editable settings of a profile, keeping every other byte this mouse already has.
    func applying(_ profile: MouseState) -> MouseState {
        var result = self
        for field in Field.allCases { result[field] = profile[field] }
        for i in 0..<Self.stageSlots { result.put(0x0C + 4*i, profile.triple(0x0C + 4*i)); result.put(0x2C + 4*i, profile.triple(0x2C + 4*i)) }
        for i in 0..<16 { result.setBinding(i, profile.binding(i)) }
        result.shortcuts.merge(profile.shortcuts) { $1 }
        result.macros.merge(profile.macros) { $1 }
        return result
    }
    var isHeaderValid: Bool {
        header.count == Self.headerSize
            && Field.allCases.allSatisfy { header[$0.rawValue] &+ header[$0.rawValue + 1] == 0x55 }
            && (0..<Self.buttonCount).allSatisfy { USBEnvelope.checksum(triple(0x60 + 4*$0)) == header[0x63 + 4*$0] }
            && (1...8).contains(self[.stageCount]) && self[.currentStage] < self[.stageCount]
    }
}
