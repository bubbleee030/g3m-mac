import Foundation

/// The 17-byte report used by the mouse: [08, command, 0, addressHi, addressLo, length, 10 data bytes, checksum].
/// All 17 bytes add up to 0x55 (mod 256).
enum USBEnvelope {
    static let length = 17
    static let chunk = 10

    enum Command {
        static let identity: UInt8 = 0x01, online: UInt8 = 0x03, battery: UInt8 = 0x04
        static let write: UInt8 = 0x07, read: UInt8 = 0x08, factoryReset: UInt8 = 0x09
        static let mouseVersion: UInt8 = 0x12, setLongRange: UInt8 = 0x16, getLongRange: UInt8 = 0x17
    }

    static func checksum<S: Sequence>(_ bytes: S) -> UInt8 where S.Element == UInt8 {
        0x55 &- bytes.reduce(UInt8(0), &+)
    }

    static func packet(_ command: UInt8, address: Int = 0, count: Int = 0, data: [UInt8] = []) -> [UInt8] {
        precondition(data.count <= chunk && (0...0xFFFF).contains(address))
        var bytes = [UInt8](repeating: 0, count: length)
        bytes[0] = 0x08; bytes[1] = command
        bytes[3] = UInt8(address >> 8); bytes[4] = UInt8(address & 0xFF); bytes[5] = UInt8(count)
        bytes.replaceSubrange(6..<6 + data.count, with: data)
        bytes[16] = checksum(bytes.prefix(16))
        return bytes
    }

    static func isValidResponse(_ response: [UInt8], to request: [UInt8]) -> Bool {
        response.count == length && response[0] == 0x08 && response[1] == request[1]
            && checksum(response.prefix(16)) == response[16]
            // Reads and writes echo address and length; matching them rejects late replies.
            && (![Command.read, Command.write].contains(request[1]) || response[2...5] == request[2...5])
    }

    static func writePackets(address: Int, bytes: [UInt8]) -> [[UInt8]] {
        stride(from: 0, to: bytes.count, by: chunk).map { offset in
            let part = Array(bytes[offset..<min(offset + chunk, bytes.count)])
            return packet(Command.write, address: address + offset, count: part.count, data: part)
        }
    }
}
