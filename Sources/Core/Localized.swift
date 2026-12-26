import Foundation

/// Two-language strings, chosen in Other → Language.
enum Localized {
    static let key = "language" // "system", "en", "zh"
    static var isChinese: Bool {
        switch UserDefaults.standard.string(forKey: key) ?? "system" {
        case "en": return false
        case "zh": return true
        default: return Locale.preferredLanguages.first?.hasPrefix("zh") ?? false
        }
    }
    private static let names = ["Volume +":"音量 +","Volume −":"音量 −","Mute":"靜音","Play/Pause":"播放／暫停","Next track":"下一首","Previous track":"上一首","Stop":"停止","Calculator":"計算機","Mail":"郵件","Left button":"滑鼠左鍵","Right button":"滑鼠右鍵","Middle button":"滑鼠中鍵","Back button":"滑鼠上一頁","Forward button":"滑鼠下一頁","Space":"空白鍵"]
    static func keyName(_ name: String) -> String { isChinese ? names[name] ?? name : name }
}
func L(_ english: String, _ chinese: String) -> String { Localized.isChinese ? chinese : english }
