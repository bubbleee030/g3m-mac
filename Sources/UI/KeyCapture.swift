import SwiftUI
import Carbon.HIToolbox

/// Mac key codes → the codes stored on the mouse.
enum KeyCapture {
    private static let letters = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z]
    private static let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9, kVK_ANSI_0]
    private static let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15]
    private static let keypad = [kVK_ANSI_KeypadClear, kVK_ANSI_KeypadDivide, kVK_ANSI_KeypadMultiply, kVK_ANSI_KeypadMinus, kVK_ANSI_KeypadPlus, kVK_ANSI_KeypadEnter, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4, kVK_ANSI_Keypad5, kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9, kVK_ANSI_Keypad0, kVK_ANSI_KeypadDecimal]
    private static let others: [(Int, UInt16)] = [
        (kVK_Return, 40), (kVK_Escape, 41), (kVK_Delete, 42), (kVK_Tab, 43), (kVK_Space, 44), (kVK_ANSI_Minus, 45), (kVK_ANSI_Equal, 46),
        (kVK_ANSI_LeftBracket, 47), (kVK_ANSI_RightBracket, 48), (kVK_ANSI_Backslash, 49), (kVK_ANSI_Semicolon, 51), (kVK_ANSI_Quote, 52),
        (kVK_ANSI_Grave, 53), (kVK_ANSI_Comma, 54), (kVK_ANSI_Period, 55), (kVK_ANSI_Slash, 56), (kVK_Help, 73), (kVK_Home, 74), (kVK_PageUp, 75),
        (kVK_ForwardDelete, 76), (kVK_End, 77), (kVK_PageDown, 78), (kVK_RightArrow, 79), (kVK_LeftArrow, 80), (kVK_DownArrow, 81), (kVK_UpArrow, 82),
        (kVK_ISO_Section, 100), (kVK_JIS_KeypadComma, 133), (kVK_JIS_Underscore, 135), (kVK_JIS_Yen, 137), (kVK_JIS_Kana, 144), (kVK_JIS_Eisu, 145)
    ]
    static let keys: [Int: UInt16] = {
        var map: [Int: UInt16] = [:]
        for (list, first) in [(letters, 4), (digits, 30), (functionKeys, 58), (keypad, 83)] {
            for (i, key) in list.enumerated() { map[key] = UInt16(first + i) }
        }
        for (key, value) in others { map[key] = value }
        return map
    }()
    /// Stored code, and the flag bit that tells left from right.
    static let modifiers: [Int: (UInt16, UInt)] = [
        kVK_Control: (1, 0x1), kVK_Shift: (2, 0x2), kVK_Option: (4, 0x20), kVK_Command: (8, 0x8),
        kVK_RightControl: (16, 0x2000), kVK_RightShift: (32, 0x4), kVK_RightOption: (64, 0x40), kVK_RightCommand: (128, 0x10)
    ]
    struct Stroke { let code: KeyNames.Code; let down: Bool; let time: TimeInterval; let known: Bool }

    static func stroke(_ event: NSEvent) -> Stroke? {
        let key = Int(event.keyCode)
        if event.type == .flagsChanged {
            guard let (value, bit) = modifiers[key] else { return nil }
            return .init(code: .init(type: InputEvent.Kind.modifier, value: value), down: event.modifierFlags.rawValue & bit != 0, time: event.timestamp, known: true)
        }
        if event.type == .keyDown && event.isARepeat { return nil }
        return .init(code: .init(type: InputEvent.Kind.key, value: keys[key] ?? 0), down: event.type == .keyDown, time: event.timestamp, known: keys[key] != nil)
    }
}

/// Swallows this app's own key events while recording, so shortcuts are recorded instead of run.
@MainActor final class KeyMonitor {
    private var token: Any?
    private var observer: NSObjectProtocol?
    func start(_ handler: @escaping (KeyCapture.Stroke) -> Void, interrupted: @escaping () -> Void) {
        stop()
        token = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { event in
            if let stroke = KeyCapture.stroke(event) { handler(stroke) }
            return nil
        }
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in interrupted() }
    }
    func stop() {
        if let token { NSEvent.removeMonitor(token) }
        if let observer { NotificationCenter.default.removeObserver(observer) }
        token = nil; observer = nil
    }
}

struct ShortcutField: View {
    @Binding var keys: [KeyNames.Code]
    let done: ([KeyNames.Code]) -> Void
    @State private var before: [KeyNames.Code] = []
    @State private var monitor = KeyMonitor()
    @State private var recording = false
    @State private var held: Set<KeyNames.Code> = []
    @State private var warning: String?

    private var text: String {
        if keys.isEmpty { return recording ? L("Press the keys together…", "請同時按下按鍵…") : L("None", "無") }
        return keys.map { KeyNames.label(type: $0.type, value: $0.value) }.joined(separator: " + ")
    }
    var body: some View {
        LabeledContent {
            Button(recording ? L("Cancel", "取消") : L("Record", "錄製")) { if recording { cancel() } else { start() } }
        } label: {
            Text(text).foregroundStyle(recording ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
            if let warning { Text(warning) }
        }
        .onDisappear(perform: cancel)
    }
    private func start() {
        before = keys; keys = []; held = []; warning = nil; recording = true
        monitor.start(receive, interrupted: cancel)
    }
    private func receive(_ stroke: KeyCapture.Stroke) {
        guard stroke.known else { warning = L("The mouse can't send that key.", "滑鼠無法送出這個按鍵。"); return }
        if stroke.down {
            guard held.insert(stroke.code).inserted, !keys.contains(stroke.code) else { return }
            if keys.count < 3 { keys.append(stroke.code) }
            else { warning = L("A shortcut can hold up to 3 keys. Use a macro for more.", "快捷鍵最多 3 個按鍵，更多請用巨集。") }
        } else {
            held.remove(stroke.code)
            if held.isEmpty, !keys.isEmpty { stop(); done(keys) }
        }
    }
    private func cancel() { if recording { stop(); keys = before } }
    private func stop() { monitor.stop(); recording = false }
}
