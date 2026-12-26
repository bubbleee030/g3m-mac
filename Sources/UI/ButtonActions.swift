import Foundation

/// Actions a button can have, grouped as in the Windows app.
enum ActionCategory: Int, CaseIterable, Identifiable {
    case mouse, keyboard, dpi, scroll, media, fire, macro, polling, off
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .mouse: return L("Mouse click", "滑鼠按鍵")
        case .keyboard: return L("Keyboard shortcut", "鍵盤快捷鍵")
        case .dpi: return "DPI"
        case .scroll: return L("Scroll", "滾動")
        case .media: return L("Media and system", "多媒體與系統")
        case .fire: return L("Rapid fire", "連點鍵")
        case .macro: return L("Macro", "巨集")
        case .polling: return L("Polling rate switch", "回報率切換")
        case .off: return L("Off", "關閉")
        }
    }
    var icon: String {
        ["computermouse","keyboard","scope","arrow.up.arrow.down","playpause","bolt","list.bullet.rectangle","waveform.path","nosign"][rawValue]
    }
    init(_ button: Int, in state: MouseState) {
        typealias K = ButtonBinding.Kind
        let b = state.binding(button)
        if b.type == K.shortcut, let events = state.shortcuts[button], ButtonActions.isMedia(events) { self = .media; return }
        switch b.type {
        case K.mouse: self = .mouse
        case K.shortcut: self = .keyboard
        case K.dpi: self = .dpi
        case K.tilt, K.scroll: self = .scroll
        case K.media: self = .media
        case K.fire: self = .fire
        case K.macro: self = .macro
        case K.pollingSwitch: self = .polling
        default: self = .off
        }
    }
}

struct ActionChoice: Identifiable {
    let title: String
    let binding: ButtonBinding
    var id: String { title }
}

enum ButtonActions {
    typealias K = ButtonBinding.Kind
    static func buttonName(_ i: Int) -> String {
        [L("Left button", "左鍵"), L("Right button", "右鍵"), L("Wheel button", "滾輪鍵"), L("Rear side button", "後側鍵"), L("Front side button", "前側鍵")][i]
    }
    private static func choice(_ title: String, _ type: UInt8, _ p1: UInt8) -> ActionChoice { .init(title: title, binding: .init(type: type, param1: p1, param2: 0)) }
    static var mouse: [ActionChoice] { [
        choice(L("Left click", "左鍵"), K.mouse, 1), choice(L("Right click", "右鍵"), K.mouse, 2), choice(L("Middle click", "中鍵"), K.mouse, 4),
        choice(L("Back", "上一頁"), K.mouse, 8), choice(L("Forward", "下一頁"), K.mouse, 16)] }
    static var dpi: [ActionChoice] { [
        choice(L("Next stage", "下一段"), K.dpi, 1), choice(L("DPI +", "DPI 增加"), K.dpi, 2), choice(L("DPI −", "DPI 減少"), K.dpi, 3)] }
    /// Named by where the page goes. Natural scrolling (on unless turned off) reverses every wheel, this one included.
    static var scroll: [ActionChoice] {
        let natural = UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true
        let back: UInt8 = natural ? 2 : 1, ahead: UInt8 = natural ? 1 : 2
        return [choice(L("Scroll up", "向上滾動"), K.scroll, back), choice(L("Scroll down", "向下滾動"), K.scroll, ahead),
                choice(L("Scroll left", "向左滾動"), K.tilt, back), choice(L("Scroll right", "向右滾動"), K.tilt, ahead)]
    }
    /// Media keys travel as shortcuts holding one consumer key: the mouse's own media code (type 10) does nothing on a Mac.
    static var media: [(String, [KeyNames.Code])] {
        KeyNames.media.map { (Localized.keyName($0.1), [KeyNames.Code(type: InputEvent.Kind.media, value: $0.0)]) }
    }
    static func isMedia(_ events: [InputEvent]) -> Bool { !events.isEmpty && events.allSatisfy { $0.type == InputEvent.Kind.media } }
    /// The Windows app's browser keys, as the shortcuts Mac browsers use.
    static var browser: [(String, [KeyNames.Code])] {
        func key(_ v: UInt16, _ extra: [UInt16] = []) -> [KeyNames.Code] { (extra + [8]).map { .init(type: 0, value: $0) } + [.init(type: 1, value: v)] }
        return [(L("Page back","上一頁"), key(47)), (L("Page forward","下一頁"), key(48)), (L("Reload page","重新載入"), key(21)), (L("Stop loading","停止載入"), key(55)),
                (L("Home page","首頁"), key(11, [2])), (L("Find on page","在網頁中尋找"), key(9))]
    }
    /// What each Windows media code (0...17) becomes on a Mac. Play opens Music when nothing is playing, so it stands in for Player.
    private static let windowsMedia: [UInt8: KeyNames.Code] = [0:205,1:205,2:181,3:182,4:183,5:226,6:233,7:234,8:0x18A,9:0x192].mapValues { .init(type: InputEvent.Kind.media, value: $0) }
    static func convertWindowsMedia(_ state: MouseState) -> MouseState {
        var result = state
        let pages: [UInt8: Int] = [11: 4, 12: 5, 13: 1, 14: 0, 15: 3, 16: 2]
        for i in 0..<MouseState.buttonCount where state.binding(i).type == K.media {
            let code = state.binding(i).param1
            if let key = windowsMedia[code] { result.setShortcut(i, ShortcutRecord.events(for: [key])) }
            else if code == 10 { result.setShortcut(i, ShortcutRecord.events(for: macShortcuts.first { $0.0 == L("Finder search","Finder 搜尋") }!.1)) }
            else if let page = pages[code] { result.setShortcut(i, ShortcutRecord.events(for: browser[page].1)) }
        }
        return result
    }
    static func title(_ button: Int, in s: MouseState) -> String {
        let b = s.binding(button)
        switch b.type {
        case K.off: return ActionCategory.off.title
        case K.pollingSwitch: return ActionCategory.polling.title
        case K.fire: return ActionCategory.fire.title
        case K.media: return L("Windows media key", "Windows 多媒體鍵")
        case K.shortcut: return s.shortcuts[button].map(shortcutTitle) ?? ActionCategory.keyboard.title
        case K.macro: return s.macros[button].map { L("Macro: ", "巨集：") + $0.title } ?? ActionCategory.macro.title
        default: return (mouse + dpi + scroll).first { $0.binding.type == b.type && $0.binding.param1 == b.param1 }?.title ?? L("Unknown", "未知")
        }
    }
    static func shortcutTitle(_ events: [InputEvent]) -> String {
        let names = events.filter(\.isDown).map(\.label)
        return names.allSatisfy { $0.count <= 1 } ? names.joined() : names.joined(separator: " ")
    }

    /// Ready-made Mac shortcuts, in place of the Windows app's Windows shortcuts.
    static var macShortcuts: [(String, [KeyNames.Code])] {
        func mod(_ v: UInt16) -> KeyNames.Code { .init(type: 0, value: v) }
        func key(_ v: UInt16) -> KeyNames.Code { .init(type: 1, value: v) }
        let ctrl = mod(1), shift = mod(2), option = mod(4), cmd = mod(8)
        return [
            (L("Copy","拷貝"),[cmd,key(6)]),(L("Paste","貼上"),[cmd,key(25)]),(L("Cut","剪下"),[cmd,key(27)]),(L("Undo","還原"),[cmd,key(29)]),(L("Redo","重做"),[cmd,shift,key(29)]),
            (L("Select all","全選"),[cmd,key(4)]),(L("Save","儲存"),[cmd,key(22)]),(L("New tab","新分頁"),[cmd,key(23)]),(L("Close tab","關閉分頁"),[cmd,key(26)]),(L("Reload","重新載入"),[cmd,key(21)]),
            (L("Mission Control","指揮中心"),[ctrl,key(82)]),(L("Space on the left","左邊的桌面"),[ctrl,key(80)]),(L("Space on the right","右邊的桌面"),[ctrl,key(79)]),
            (L("Finder search","Finder 搜尋"),[cmd,option,key(44)]),(L("Spotlight","Spotlight"),[cmd,key(44)]),(L("Switch app","切換 App"),[cmd,key(43)]),(L("Screenshot area","擷取選取範圍"),[cmd,shift,key(33)]),(L("Screenshot tool","截圖工具"),[cmd,shift,key(34)]),
            (L("Force quit","強制結束"),[cmd,option,key(41)]),(L("Lock screen","鎖定螢幕"),[ctrl,cmd,key(20)])
        ]
    }
}
