import Foundation

/// The Windows app's profile JSON (HECATE 1.1.44, g3mpro_upgrades).
enum ProfileCodec {
    typealias Object = [String: Any]
    static let pairs: [(String, Int)] = [("reportRate",0),("maxDPI",2),("currentDPI",4),("xSpindown",6),("ySpindown",8),("silenceHeight",0x0A),("keyDebounceTime",0xA9),("motionSyncEnable",0xAB),("allLedOffTime",0xAD),("linearCorrectionEnable",0xAF),("rippleControlEnable",0xB1),("moveOffLedEnable",0xB3),("sensorCustomSleepTimeEnable",0xB5),("sensorSleepTime",0xB7),("sensorPowerSavingModeEnable",0xB9),("sensorAngleTune",0xBD),("enableSensorAngleTune",0xBF),("enableWheelToChangeDPI",0xC1)]
    private static let led = ["mode","brightness","breathSpeed","enable"]
    private static let bar = ["mode","Red","Green","Blue","speed","brightness"]

    /// Factory settings shipped with the Windows app.
    static let factory: MouseState = {
        var s = MouseState(header: Array(repeating: 0xFF, count: MouseState.headerSize))
        let defaults: [Int: UInt8] = [0:1,2:6,4:2,6:0,8:0,0x0A:1,0xA9:8,0xAB:1,0xAD:6,0xAF:0,0xB1:0,0xB3:0,0xB5:0,0xB7:6,0xB9:0,0xBD:2,0xBF:1,0xC1:1,0x4C:2,0x4E:128,0x50:3,0x52:0,0xA7:0]
        for (offset, value) in defaults { s.put(offset, [value]) }
        s.put(0xA0, [1,255,0,255,7,9])
        let colors: [[UInt8]] = [[255,0,0],[0,255,0],[0,255,150],[255,100,0],[0,0,255],[255,0,255],[255,0,255],[255,0,255]]
        for (i, dpi) in [400,800,1600,3200,6400,12000,12000,12000].enumerated() { s.setDPI(i, dpi); s.setColor(i, colors[i]) }
        let keys: [[UInt8]] = [[1,1,1],[1,2,2],[1,4,4],[1,8,8],[1,16,16],[2,1,1],[0,0,0],[0,0,0],[7,0,0],[2,2,2],[2,3,3]] + Array(repeating: [0,0,0], count: 5)
        for (i, k) in keys.enumerated() { s.put(0x60 + 4*i, k) }
        return s
    }()

    static func encode(_ s: MouseState) throws -> Data {
        let h = s.header
        var mouse: Object = ["sensitivityNegativeX":5.0484465428275496e-37,"sensitivityNegativeY":5.0484465428275496e-37,"sensitivityPositiveX":5.0484411618414466e-37,"sensitivityPositiveY":5.0484465428275496e-37]
        for (key, at) in pairs { mouse[key] = Int(h[at]) }
        func event(_ e: InputEvent) -> Object { ["type":Int(e.type),"keyState":Int(e.keyState),"delay":Int(e.delay),"value_0":Int(e.value_0),"value_1":Int(e.value_1)] }
        func named(_ keys: [String], _ at: Int, step: Int = 1) -> Object { Dictionary(uniqueKeysWithValues: keys.enumerated().map { ($1, Int(h[at + step*$0])) }) }
        var barObject = named(bar, 0xA0); barObject["enable"] = Int(h[0xA7])
        let root: Object = [
            "MouseConfig": mouse,
            "DPIConfig": (0..<8).map { named(["xDPI","yDPI","DPIex"], 0x0C + 4*$0).merging(named(["Red","Green","Blue"], 0x2C + 4*$0)) { $1 } },
            "DPILed": named(led, 0x4C, step: 2), "LedBar": barObject,
            "Keys": (0..<16).map { named(["type","param1","param2"], 0x60 + 4*$0) },
            "ShortCutKey": (0..<16).map { i -> Object in let e = s.shortcuts[i] ?? []; return ["contextCount": e.count, "context": e.map(event)] },
            "MacroKey": (0..<16).map { i -> Object in
                let m = s.macros[i], e = m?.events ?? [], n = m?.nameBytes ?? []
                return ["nameLength": n.count, "name": n.map(Int.init), "contextCount": e.count, "context": e.map(event)]
            }
        ]
        return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .prettyPrinted])
    }

    /// For files from outside the app. The format has 16 slots but only 5 buttons are shown,
    /// so the other slots go back to factory: they could hold a shortcut or macro nobody sees.
    static func decodeImport(_ data: Data) throws -> MouseState {
        var s = try decode(data)
        for i in MouseState.buttonCount..<16 {
            s.setBinding(i, factory.binding(i))
            s.shortcuts[i] = nil
            s.macros[i] = nil
        }
        // A button must run the shortcut or macro shown for it, not one stored under another button.
        for i in 0..<MouseState.buttonCount {
            let b = s.binding(i)
            if b.type == ButtonBinding.Kind.shortcut { s.setBinding(i, .init(type: b.type, param1: 0, param2: 0)) } else { s.shortcuts[i] = nil }
            if b.type == ButtonBinding.Kind.macro { s.setBinding(i, .init(type: b.type, param1: UInt8(i), param2: b.param2)) } else { s.macros[i] = nil }
        }
        return s
    }

    static func decode(_ data: Data) throws -> MouseState {
        let bad = G3MError.message(L("This is not a valid G3M Pro profile.", "這不是有效的 G3M Pro 設定檔。"))
        guard data.count <= 4_194_304, let root = try? JSONSerialization.jsonObject(with: data.droppingBOM) as? Object else { throw bad }
        func byte(_ o: Object?, _ key: String) throws -> UInt8 {
            guard let n = o?[key] as? NSNumber, let v = UInt8(exactly: n.doubleValue) else { throw bad }
            return v
        }
        func rows(_ key: String, _ count: Int) throws -> [Object] {
            guard let list = root[key] as? [Object], list.count == count else { throw bad }
            return list
        }
        func events(_ o: Object, max: Int) throws -> [InputEvent] {
            guard let list = o["context"] as? [Object], list.count == Int(try byte(o, "contextCount")), list.count <= max else { throw bad }
            return try list.map { e in
                guard let d = e["delay"] as? NSNumber, let delay = UInt32(exactly: d.doubleValue), delay <= UInt32(Int32.max) else { throw bad }
                return try .init(type: byte(e, "type"), keyState: byte(e, "keyState"), delay: delay, value_0: byte(e, "value_0"), value_1: byte(e, "value_1"))
            }
        }
        var s = factory
        let mouse = root["MouseConfig"] as? Object
        for (key, at) in pairs { s.put(at, [try byte(mouse, key)]) }
        for (i, row) in try rows("DPIConfig", 8).enumerated() {
            s.put(0x0C + 4*i, try ["xDPI","yDPI","DPIex"].map { try byte(row, $0) })
            s.put(0x2C + 4*i, try ["Red","Green","Blue"].map { try byte(row, $0) })
        }
        for (i, row) in try rows("Keys", 16).enumerated() { s.put(0x60 + 4*i, try ["type","param1","param2"].map { try byte(row, $0) }) }
        for (i, row) in try rows("ShortCutKey", 16).enumerated() {
            let e = try events(row, max: 6)
            if e.count >= 2 { s.shortcuts[i] = e.map { var x = $0; x.delay = 0; return x } }
        }
        if root["MacroKey"] != nil {
            for (i, row) in try rows("MacroKey", 16).enumerated() {
                let e = try events(row, max: 70)
                guard e.count >= 2, let name = row["name"] as? [NSNumber], (1...30).contains(name.count) else { continue }
                let b = s.binding(i)
                s.macros[i] = MacroFile(title: String(decoding: name.map(\.uint8Value), as: UTF8.self), events: e,
                                        playType: b.type == ButtonBinding.Kind.macro ? Int32(b.param2) : 1)
            }
        }
        // Values outside what the Windows controls can produce are refused, not sent to the mouse.
        let allowed: [MouseState.Field: [UInt8]] = [.pollingRate:[1,2,4,8],.stageCount:Array(1...6),.liftOff:[1,2],.motionSync:[0,1],.angleSnap:[0,1],.ripple:[0,1],.customSensorSleep:[0,1],.idleSleep:Choices.idleSleep.map(\.0),.sensorSleep:Choices.sensorSleep.map(\.0)]
        guard s.isHeaderValid, allowed.allSatisfy({ $1.contains(s[$0]) }) else { throw bad }
        guard s.hasLeftClick else { throw G3MError.message(L("This profile has no left-click button, so it was not loaded.", "這個設定檔沒有左鍵，因此未載入。")) }
        for i in 0..<16 {
            let type = s.binding(i).type
            if type == ButtonBinding.Kind.shortcut, s.shortcuts[i] == nil { throw bad }
            if type == ButtonBinding.Kind.macro, s.macros[i] == nil { throw bad }
        }
        return s
    }
}

/// Stored code and its meaning, in the order the Windows menus use.
enum Choices {
    static let polling: [(UInt8, Int)] = [(8,125),(4,250),(2,500),(1,1000)]
    static let idleSleep: [(UInt8, Int)] = [(6,60),(30,300),(60,600),(90,900),(120,1200),(150,1500),(180,1800),(210,2100)]
    static let sensorSleep: [(UInt8, Int)] = [(3,30),(6,60),(12,120),(30,300),(60,600),(90,900)]
    static func duration(_ seconds: Int) -> String {
        seconds < 60 ? L("\(seconds) sec", "\(seconds) 秒") : L("\(seconds/60) min", "\(seconds/60) 分鐘")
    }
}
