import Foundation

/// DPI encoding of the 32000-DPI sensor, taken from the Windows slider:
/// 50-6000 in steps of 50, then up to 32000 in steps of 100.
enum G3MDPI {
    static let range = 50...32000

    static func rounded(_ value: Int) -> Int {
        let v = min(max(value, range.lowerBound), range.upperBound), step = v <= 6000 ? 50 : 100
        return (v + step/2) / step * step
    }
    static func dpi(low: UInt8, extra: UInt8) -> Int {
        let n = Int(low) | Int(extra >> 6) << 8
        return extra & 0x03 != 0 ? n * 100 : (n + 1) * 50
    }
    /// [x, y, extra]; X and Y are always linked, as on Windows.
    static func record(for value: Int) -> [UInt8] {
        let v = rounded(value)
        let n = v <= 26000 ? v/50 - 1 : v/100
        let high = n >> 8, low = UInt8(n & 0xFF)
        return [low, low, UInt8(high << 2 | high << 6 | (v <= 26000 ? 0 : 0x22))]
    }
}
