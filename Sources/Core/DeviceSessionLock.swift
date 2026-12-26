import Foundation
import Darwin

/// Serialize helper processes without seizing the ordinary mouse input device.
final class DeviceSessionLock {
    private let descriptor: Int32
    private init(_ descriptor: Int32) { self.descriptor = descriptor }
    deinit { flock(descriptor, LOCK_UN); close(descriptor) }
    static func acquire() -> DeviceSessionLock? {
        let path = NSTemporaryDirectory() + "g3m-configuration-\(getuid()).lock"
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { return nil }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_uid == getuid(), flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor); return nil
        }
        return DeviceSessionLock(descriptor)
    }
}
