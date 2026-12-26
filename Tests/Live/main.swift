import Foundation
import IOKit.hid
// Writes each kind of setting to a connected mouse, reads it back, then restores the original.
// Never sends factory reset, pairing or firmware commands. Argument: a folder for the backup.
setbuf(stdout, nil)
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
guard IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted else { print("NO PERMISSION"); exit(2) }
guard let (device, route) = MouseLink.find() else { print("NO MOUSE"); exit(2) }
let s = try MouseSession(device, connection: route)
let original = try s.readState()
print("connected:", route, "info:", MouseLink.info(s, device, route))
try JSONSerialization.data(withJSONObject: ["header": original.header.map(Int.init)]).write(to: folder.appending(path: "live-backup-\(Int(Date().timeIntervalSince1970)).json"))
var current = original, failures = 0
func apply(_ next: MouseState) throws { for w in try next.writes(from: current) { try s.write(w) }; current = next }
func check(_ name: String, _ body: () throws -> Bool) {
    do { let ok = try body(); print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }
    catch { print("FAIL", name, error.localizedDescription); failures += 1 }
}
func trial(_ name: String, _ change: (inout MouseState) throws -> Void) {
    check(name) {
        var next = original; try change(&next)
        try apply(next)
        let back = try s.readState()
        let same = back.header == next.header
            && next.shortcuts.allSatisfy { back.shortcuts[$0.key] == $0.value } && next.macros.allSatisfy { back.macros[$0.key] == $0.value }
        try apply(original)
        return same
    }
}
let values: [(MouseState.Field, [UInt8])] = [(.pollingRate,[1,2,4,8]),(.liftOff,[1,2]),(.motionSync,[0,1]),(.angleSnap,[0,1]),(.ripple,[0,1]),(.customSensorSleep,[0,1]),(.idleSleep,Choices.idleSleep.map(\.0)),(.sensorSleep,Choices.sensorSleep.map(\.0)),(.currentStage,[0,1,2])]
for (field, list) in values { for v in list where v != original[field] { trial("\(field) = \(v)") { $0[field] = v } } }
for i in 0..<original.stageCount { trial("stage \(i + 1) DPI and color") { $0.setDPI(i, 26100 + 100 * i); $0.setColor(i, [1, 2, UInt8(i)]) } }
trial("remove a stage") { $0.removeStage(0) }

func macro(_ name: String, _ n: Int, play: Int32 = 1) -> MacroFile {
    .init(title: name, events: (0..<n).map { .init(type: 1, down: $0 % 2 == 0, delay: UInt32(20 + $0), value: UInt16(4 + $0 / 2 % 20)) }, playType: play)
}
func store(_ at: Int, _ bytes: [UInt8]) throws -> Bool { try s.write(.init(address: at, bytes: bytes)); return try s.read(at, bytes.count) == bytes }
// Unassigned slots first: these bytes run nothing.
let slot0 = MouseState.macroBase
check("macro storage: 10 events") { try store(slot0, macro("One", 10).deviceRecord()) }
check("macro storage: overwrite with 4") { try store(slot0, macro("Second", 4).deviceRecord()) }
check("macro storage: overwrite with 70") { try store(slot0, macro("Longest name allowed is 30 byt", 70).deviceRecord()) }
check("macro storage: back to empty") { try store(slot0, [0] + Array(repeating: 0xFF, count: 30) + [0, 0x55]) }

let back = 3 // a side button
func key(_ v: UInt16) -> KeyNames.Code { .init(type: 1, value: v) }
let cmd = KeyNames.Code(type: 0, value: 8), shift = KeyNames.Code(type: 0, value: 2)
trial("shortcut Cmd-C on a side button") { $0.setShortcut(back, ShortcutRecord.events(for: [cmd, key(6)])) }
trial("shortcut replaced by three keys") { $0.setShortcut(back, ShortcutRecord.events(for: [cmd, shift, key(33)])) }
for play in [1, 252, 253, 254, 255] as [Int32] { trial("macro on a side button, play mode \(play)") { try $0.setMacro(back, macro("Side \(play)", 6, play: play)) } }
for (type, params) in [(0,[0]),(1,[1,2,4,8,16]),(2,[1,2,3]),(3,[1,2]),(4,[50]),(7,[0]),(10,Array(0...17)),(11,[1,2])] as [(UInt8, [UInt8])] {
    for p in params where original.binding(back) != .init(type: type, param1: p, param2: 0) { trial("button action \(type):\(p)") { $0.setBinding(back, .init(type: type, param1: p, param2: 0)) } }
}
if let long = MouseLink.info(s, device, route).longRange {
    check("long-distance mode on/off") { try MouseLink.setLongRange(s, !long); try MouseLink.setLongRange(s, long); return true }
}
try? apply(original)
let final = try s.readState()
print(final.header == original.header ? "RESTORED" : "NOT RESTORED"); print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
