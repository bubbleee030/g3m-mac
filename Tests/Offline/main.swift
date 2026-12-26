import Foundation
// Offline checks against byte values produced by the Windows app.
var failures = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }
func hex(_ s: String) -> [UInt8] { s.split(separator: " ").map { UInt8($0, radix: 16)! } }

for (dpi, low, ex) in [(6100,0x79,0x00),(26000,0x07,0x88),(26100,0x05,0x66),(32000,0x40,0x66)] {
    let r = G3MDPI.record(for: dpi)
    check("DPI \(dpi)", r == [UInt8(low), UInt8(low), UInt8(ex)] && G3MDPI.dpi(low: r[0], extra: r[2]) == dpi)
}
check("every DPI step round-trips", (Array(stride(from: 50, through: 6000, by: 50)) + Array(stride(from: 6100, through: 32000, by: 100))).allSatisfy { let r = G3MDPI.record(for: $0); return G3MDPI.dpi(low: r[0], extra: r[2]) == $0 })
check("shortcut A", try ShortcutRecord.encode(ShortcutRecord.events(for: [.init(type: 1, value: 4)])) == hex("02 81 04 00 41 04 00 89"))
let polling = USBEnvelope.writePackets(address: 0, bytes: [2, 0x53])[0]
check("polling 500 packet", Array(polling.prefix(8)) == hex("08 07 00 00 00 02 02 53") && polling.last == 0xEF)
check("battery packet", USBEnvelope.packet(4).last == 0x49)
check("version packet", USBEnvelope.packet(0x12).last == 0x3B)
check("reset packet", USBEnvelope.packet(9).last == 0x44)
let f = ProfileCodec.factory
check("factory header valid", f.isHeaderValid)
var s = f
s.setShortcut(3, ShortcutRecord.events(for: [.init(type: 0, value: 8), .init(type: 1, value: 6)]))
let macro = MacroFile(title: "測試 A", events: [.init(type: 1, down: true, delay: 0, value: 4), .init(type: 1, down: false, delay: 300, value: 4)], playType: 254)
try s.setMacro(4, macro)
let back = try ProfileCodec.decode(ProfileCodec.encode(s))
check("profile round trip", back == s)
var hidden = s
hidden.setShortcut(5, ShortcutRecord.events(for: [.init(type: 1, value: 6)]))
try hidden.setMacro(8, macro)
check("import drops hidden slots, keeps the 5 buttons", try ProfileCodec.decode(ProfileCodec.encode(hidden)) == hidden && ProfileCodec.decodeImport(ProfileCodec.encode(hidden)) == s)
var crossed = s
crossed.macros[2] = MacroFile(title: "other", events: macro.events, playType: 1)
crossed.shortcuts[0] = s.shortcuts[3]
crossed.setBinding(4, .init(type: ButtonBinding.Kind.macro, param1: 2, param2: 254))
crossed.setBinding(3, .init(type: ButtonBinding.Kind.shortcut, param1: 1, param2: 1))
check("import makes buttons run what is shown", try ProfileCodec.decodeImport(ProfileCodec.encode(crossed)) == s)
check("mac file round trip", try MacroFile.decode(macro.encoded()) == macro)
check("macro record round trip", MacroFile.fromDevice(try macro.deviceRecord(), playType: 254) == macro)
let w = try s.writes(from: f)
check("contents before bindings", w.map(\.address) == [0x160, 0x900, 0x6C, 0x70])
check("no difference, no writes", try s.writes(from: s).isEmpty)
var r = f; r.removeStage(0)
check("remove stage 1", r.stageCount == 5 && (0..<5).map(r.dpi) == [800,1600,3200,6400,12000] && r[.currentStage] == 1 && r.isHeaderValid)
r = f; r[.currentStage] = 5; r.removeStage(5)
check("remove active last stage", r.stageCount == 5 && r[.currentStage] == 4)
check("oversized shortcut refused", (try? ShortcutRecord.encode(ShortcutRecord.events(for: (4..<8).map { .init(type: 1, value: $0) }))) == nil)
check("invalid profile refused", (try? ProfileCodec.decode(Data("{}".utf8))) == nil)
print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED"); exit(failures == 0 ? 0 : 1)
