import Foundation
import IOKit
import IOKit.hid

/// An open connection used for one operation, on one thread.
final class MouseSession {
    private let device: IOHIDDevice
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: USBEnvelope.length)
    private let runLoop = CFRunLoopGetCurrent()!
    private let mode = CFRunLoopMode.defaultMode.rawValue
    private let lease: DeviceSessionLock
    private var request: [UInt8] = []
    private var response: [UInt8]?

    init(_ target: MouseDevice, connection: MouseConnection) throws {
        guard let lease = DeviceSessionLock.acquire() else {
            throw G3MError.message(L("Another copy of the app is talking to the mouse.", "另一個程式正在與滑鼠通訊。"))
        }
        self.lease = lease
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(target.id))
        defer { if service != 0 { IOObjectRelease(service) } }
        guard service != 0, let device = IOHIDDeviceCreate(kCFAllocatorDefault, service) else { throw MouseLink.Failure.disconnected }
        self.device = device
        guard IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { throw MouseLink.Failure.noPermission }
        IOHIDDeviceRegisterInputReportCallback(device, buffer, USBEnvelope.length, { context, status, _, _, id, bytes, count in
            guard let context, status == kIOReturnSuccess, id == 0x08, count == USBEnvelope.length else { return }
            let me = Unmanaged<MouseSession>.fromOpaque(context).takeUnretainedValue()
            let reply = Array(UnsafeBufferPointer(start: bytes, count: count))
            if USBEnvelope.isValidResponse(reply, to: me.request) { me.response = reply }
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, runLoop, mode)
        if connection == .wirelessReceiver { try checkReceiver() }
    }
    deinit {
        IOHIDDeviceRegisterInputReportCallback(device, buffer, USBEnvelope.length, nil, nil)
        IOHIDDeviceUnscheduleFromRunLoop(device, runLoop, mode)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        buffer.deallocate()
    }

    /// Every command here is safe to repeat: reads, or writes of the same bytes to the same place.
    func exchange(_ packet: [UInt8], attempts: Int = 3, timeout: TimeInterval = 0.5) throws -> [UInt8] {
        for _ in 0..<attempts {
            request = packet; response = nil
            let sent = packet.withUnsafeBufferPointer { IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0x08, $0.baseAddress!, $0.count) }
            if sent == kIOReturnNoDevice || sent == kIOReturnNotAttached { throw MouseLink.Failure.disconnected }
            guard sent == kIOReturnSuccess else { continue }
            let deadline = Date().addingTimeInterval(timeout)
            while response == nil, Date() < deadline { CFRunLoopRunInMode(.defaultMode, 0.05, true) }
            if let response { return response }
        }
        throw MouseLink.Failure.noReply
    }

    private func checkReceiver() throws {
        guard try exchange(USBEnvelope.packet(USBEnvelope.Command.online))[6] > 0 else { throw MouseLink.Failure.asleep }
        let reply = try exchange(USBEnvelope.packet(USBEnvelope.Command.identity, count: 8, data: (0..<4).map { _ in .random(in: 0...255) }))
        guard reply[10] == 0x2D, reply[11] == 0x05 else { throw MouseLink.Failure.otherMouse }
    }

    func read(_ address: Int, _ count: Int) throws -> [UInt8] {
        var result: [UInt8] = []
        while result.count < count {
            let packet = USBEnvelope.packet(USBEnvelope.Command.read, address: address + result.count, count: USBEnvelope.chunk)
            result += try exchange(packet)[6...15]
        }
        return Array(result.prefix(count))
    }

    func readState() throws -> MouseState {
        var state = MouseState(header: try read(0, MouseState.headerSize))
        guard state.isHeaderValid else { throw MouseLink.Failure.unreadable }
        for button in 0..<16 {
            switch state.binding(button).type {
            case ButtonBinding.Kind.shortcut:
                state.shortcuts[button] = ShortcutRecord.decode(try read(MouseState.shortcutBase + MouseState.shortcutSize*button, 20))
            case ButtonBinding.Kind.macro:
                let base = MouseState.macroBase + MacroFile.slotSize*button
                let count = Int(try read(base + MacroFile.countOffset, 1)[0])
                guard (2...MacroFile.maxEvents).contains(count) else { continue }
                state.macros[button] = .fromDevice(try read(base, MacroFile.recordLength(count: count)), playType: state.binding(button).param2)
            default: break
            }
        }
        return state
    }

    /// Write, then read back: an acknowledgement alone does not prove the bytes were stored.
    func write(_ item: MouseState.Write) throws {
        for _ in 0..<2 {
            for packet in USBEnvelope.writePackets(address: item.address, bytes: item.bytes) { _ = try exchange(packet) }
            if try read(item.address, item.bytes.count) == item.bytes { return }
        }
        throw MouseLink.Failure.notStored(item.address)
    }
}

/// Serialises all mouse traffic onto one background queue.
final class MouseLink: @unchecked Sendable {
    enum Failure: LocalizedError {
        case disconnected, noPermission, asleep, otherMouse, noReply, unreadable, notStored(Int)
        /// The mouse is fine but can't be talked to at the moment.
        var isOutOfReach: Bool {
            switch self { case .disconnected, .asleep, .noReply: return true; default: return false }
        }
        var errorDescription: String? {
            switch self {
            case .disconnected: return L("The mouse was disconnected.", "滑鼠已中斷連線。")
            case .noPermission: return L("Input Monitoring permission is needed to talk to the mouse.", "需要「輸入監控」權限才能與滑鼠通訊。")
            case .asleep: return L("The mouse is asleep. Move it to wake it up.", "滑鼠休眠中，移動一下即可喚醒。")
            case .otherMouse: return L("The receiver is paired with a different mouse model.", "接收器配對的是其他型號的滑鼠。")
            case .noReply: return L("The mouse did not answer. Move it or reconnect it, then try again.", "滑鼠沒有回應，請移動或重新連接後再試。")
            case .unreadable: return L("The mouse returned settings this app cannot read.", "滑鼠回傳了無法辨識的設定。")
            case .notStored(let address): return L("The mouse did not keep the change (address \(String(address, radix: 16))).", "滑鼠未儲存此變更（位址 \(String(address, radix: 16))）。")
            }
        }
    }
    struct Info: Sendable { var battery: Int?, charging = false, firmware: String?, receiver: String?, longRange: Bool? }

    private let queue = DispatchQueue(label: "g3m.mouse", qos: .userInitiated)

    static func find() -> (MouseDevice, MouseConnection)? {
        let devices = DeviceDiscovery.scan().devices
        if let d = devices.first(where: \.isProfileReadCandidate) { return (d, .wiredUSB) }
        if let d = devices.first(where: \.isReceiverReadCandidate) { return (d, .wirelessReceiver) }
        return nil
    }

    /// Over Bluetooth the mouse offers only pointer input, device information and its battery: no settings channel.
    static func isOnBluetooth() -> Bool { DeviceDiscovery.scan().devices.contains { $0.vendorID == 0x25A7 } }

    /// macOS already reads the battery of Bluetooth mice, so ask it rather than the mouse.
    static func bluetoothBattery() async -> Int? {
        await Task.detached { () -> Int? in
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset"); process.arguments = ["-g", "accps"]
            process.standardOutput = pipe
            guard (try? process.run()) != nil else { return nil }
            let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            guard let line = text.split(separator: "\n").first(where: { $0.contains("HECATE G3M Pro") }), let percent = line.firstIndex(of: "%") else { return nil }
            return Int(String(line[..<percent].reversed().prefix(while: \.isNumber).reversed()))
        }.value
    }

    func run<T: Sendable>(_ body: @escaping @Sendable (MouseSession, MouseDevice, MouseConnection) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { done in
            queue.async {
                done.resume(with: Result {
                    guard let (device, connection) = Self.find() else { throw Failure.disconnected }
                    return try body(MouseSession(device, connection: connection), device, connection)
                })
            }
        }
    }

    static func info(_ s: MouseSession, _ device: MouseDevice, _ connection: MouseConnection) -> Info {
        var info = Info()
        if let r = try? s.exchange(USBEnvelope.packet(USBEnvelope.Command.battery)), r[6] <= 100 { info.battery = Int(r[6]); info.charging = r[7] == 1 }
        if let r = try? s.exchange(USBEnvelope.packet(USBEnvelope.Command.mouseVersion)) { info.firmware = String(format: "v%X.%02X", r[6], r[7]) }
        if let r = try? s.exchange(USBEnvelope.packet(USBEnvelope.Command.getLongRange)), r[6] <= 1 { info.longRange = r[6] == 1 }
        if connection == .wirelessReceiver, let v = device.descriptorVersion { info.receiver = String(format: "v%X.%02X", v >> 8, v & 0xFF) }
        return info
    }

    static func setLongRange(_ s: MouseSession, _ on: Bool) throws {
        let value: UInt8 = on ? 1 : 0
        _ = try s.exchange(USBEnvelope.packet(USBEnvelope.Command.setLongRange, count: 10, data: [value]))
        guard try s.exchange(USBEnvelope.packet(USBEnvelope.Command.getLongRange))[6] == value else { throw Failure.notStored(0x16) }
    }
}
