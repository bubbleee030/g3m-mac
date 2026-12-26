import Foundation

/// Key codes the mouse sends (USB HID usages) with Mac names.
enum KeyNames {
    struct Code: Hashable, Sendable { let type: UInt8; let value: UInt16 }

    static let modifiers: [(UInt16, String)] = [(1,"⌃"),(2,"⇧"),(4,"⌥"),(8,"⌘"),(16,"R⌃"),(32,"R⇧"),(64,"R⌥"),(128,"R⌘")]
    static let media: [(UInt16, String)] = [(233,"Volume +"),(234,"Volume −"),(226,"Mute"),(205,"Play/Pause"),(181,"Next track"),(182,"Previous track"),(183,"Stop"),(0x192,"Calculator"),(0x18A,"Mail")]
    static let mouse: [(UInt16, String)] = [(1,"Left button"),(2,"Right button"),(4,"Middle button"),(8,"Back button"),(16,"Forward button")]
    static let keys: [(UInt16, String)] = {
        var list = (0..<26).map { (UInt16(4 + $0), String(UnicodeScalar(UInt8(65 + $0)))) }
        list += (0..<10).map { (UInt16(30 + $0), String(($0 + 1) % 10)) }
        list += [(40,"Return"),(41,"Esc"),(42,"Delete ⌫"),(43,"Tab"),(44,"Space"),(45,"-"),(46,"="),(47,"["),(48,"]"),(49,"\\"),(50,"Non-US #"),(51,";"),(52,"'"),(53,"`"),(54,","),(55,"."),(56,"/"),(57,"Caps Lock")]
        list += (0..<12).map { (UInt16(58 + $0), "F\($0 + 1)") }
        list += [(70,"Print Screen (F13)"),(71,"Scroll Lock (F14)"),(72,"Pause (F15)"),(73,"Insert"),(74,"Home"),(75,"Page Up"),(76,"Delete ⌦"),(77,"End"),(78,"Page Down"),(79,"→"),(80,"←"),(81,"↓"),(82,"↑"),(83,"Num Lock"),(84,"Num /"),(85,"Num *"),(86,"Num -"),(87,"Num +"),(88,"Num Enter")]
        list += (0..<9).map { (UInt16(89 + $0), "Num \($0 + 1)") }
        list += [(98,"Num 0"),(99,"Num ."),(100,"ISO <>"),(101,"Menu"),(133,"Num ,"),(135,"JIS _"),(136,"JIS Kana"),(137,"JIS ¥"),(138,"JIS 変換"),(139,"JIS 無変換"),(144,"JIS かな / 한영"),(145,"JIS 英数 / 한자")]
        return list
    }()
    private static let table: [Code: String] = {
        var t: [Code: String] = [:]
        for (list, type) in [(modifiers, InputEvent.Kind.modifier), (keys, InputEvent.Kind.key), (media, InputEvent.Kind.media), (mouse, InputEvent.Kind.mouse)] {
            for (value, name) in list { t[Code(type: type, value: value)] = name }
        }
        return t
    }()
    static func label(type: UInt8, value: UInt16) -> String {
        let name = table[Code(type: type, value: value)] ?? String(format: "Code %X:%X", type, value)
        return Localized.keyName(name)
    }
}
