extension MouseDevice {
    /// Explicit observed wired identity; receiver and keyboard services are not interchangeable.
    var isProfileReadCandidate: Bool {
        vendorID == 0x35BB && productID == 0xD3FC && transport == "USB"
        && usagePage == 0xFF05 && maxInputBytes == 17 && maxOutputBytes == 17
        && reportDescriptorHex.contains("0602ff0902a1018508150026ff00750895100902810009029100")
    }
}

extension MouseDevice {
    static let observedReceiverDescriptor = "05010902a10185010901a1000509190129051500250195057501810295017503810105010930093116018026ff7f75109502810609381581257f750895018106050c0a380295018106c0c00603ff0900a10185020900150026ff00750895078102c0050c0901a101850526140519002a1405751095018100c005010980a1018503198129832501950375018102950175058101c00602ff0902a101850826ff00750895100902810009029100c00604ff0902a101850609029507b102c0"
    var isReceiverReadCandidate:Bool {
        vendorID == 0x35BB && productID == 0xD3FB && transport == "USB"
        && usagePage == 1 && usage == 2 && maxInputBytes == 17 && maxOutputBytes == 17 && maxFeatureBytes == 8
        && reportDescriptorHex == Self.observedReceiverDescriptor
    }
}

extension MouseDevice {
    func matches(_ connection:MouseConnection) -> Bool {
        connection == .wiredUSB ? isProfileReadCandidate : isReceiverReadCandidate
    }
}
