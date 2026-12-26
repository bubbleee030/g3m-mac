import Foundation
import IOKit
import IOKit.hid

struct MouseDevice: Identifiable, Codable {
    let id: UInt64
    let name: String
    let vendorID: Int
    let productID: Int
    let transport: String
    let usagePage: Int
    let usage: Int
    let maxInputBytes: Int
    let maxOutputBytes: Int
    let maxFeatureBytes: Int
    let reportDescriptorHex: String
    var descriptorVersion:Int? = nil

    var identity: String { String(format: "%04X:%04X", vendorID, productID) }
}

struct DiscoverySnapshot: Codable {
    let capturedAt: Date
    let mode: String
    let inputMonitoringAccess: String
    let devices: [MouseDevice]
    let error: String?

    func json() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return (try? String(data: encoder.encode(self), encoding: .utf8)) ?? "{}"
    }
}

enum DeviceDiscovery {
    static func permissionStatus() -> String {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
        case kIOHIDAccessTypeGranted: return "granted"
        case kIOHIDAccessTypeDenied: return "denied"
        default: return "not determined"
        }
    }

    static func scan() -> DiscoverySnapshot {
        var iterator: io_iterator_t = 0
        let result = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iterator)
        guard result == KERN_SUCCESS else {
            return DiscoverySnapshot(capturedAt: Date(), mode: "passive-registry-only", inputMonitoringAccess: permissionStatus(), devices: [], error: "Registry query failed: \(result)")
        }
        defer { IOObjectRelease(iterator) }
        var devices: [MouseDevice] = []
        var seen = Set<UInt64>()
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }
            var properties: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dictionary = properties?.takeRetainedValue() as? [String: Any] else { continue }
            func number(_ key: String) -> Int { (dictionary[key] as? NSNumber)?.intValue ?? 0 }
            let vendor = number("VendorID")
            let product = number("ProductID")
            let name = dictionary["Product"] as? String ?? "Unnamed HID device"
            let knownUSB = vendor == 0x35BB && [0xD3FC, 0xD3FB].contains(product)
            let observedBLE = vendor == 0x25A7 && product == 0xFA6C && name == "HECATE G3M Pro"
            guard knownUSB || observedBLE else { continue }
            var registryID: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(service, &registryID) == KERN_SUCCESS,
                  seen.insert(registryID).inserted else { continue }
            let descriptor = dictionary["ReportDescriptor"] as? Data ?? Data()
            devices.append(MouseDevice(id: registryID, name: name, vendorID: vendor, productID: product,
                transport: dictionary["Transport"] as? String ?? "Unknown", usagePage: number("PrimaryUsagePage"),
                usage: number("PrimaryUsage"), maxInputBytes: number("MaxInputReportSize"),
                maxOutputBytes: number("MaxOutputReportSize"), maxFeatureBytes: number("MaxFeatureReportSize"),
                reportDescriptorHex: descriptor.map { String(format: "%02x", $0) }.joined(),
                descriptorVersion:(dictionary[kIOHIDVersionNumberKey] as? NSNumber)?.intValue))
        }
        return DiscoverySnapshot(capturedAt: Date(), mode: "passive-registry-only", inputMonitoringAccess: permissionStatus(), devices: devices.sorted { $0.id < $1.id }, error: nil)
    }
}
