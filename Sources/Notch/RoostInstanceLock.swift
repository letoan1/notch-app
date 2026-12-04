import Darwin
import Foundation

/// Các bản .app dùng chung một khoá. Kernel tự nhả khoá khi Roost thoát.
final class RoostInstanceLock {
    private let descriptor: Int32

    static func acquireForCurrentUser() throws -> RoostInstanceLock? {
        let fm = FileManager.default
        let support = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let file = support.appendingPathComponent(".io.github.letoan1.roost.lock")
        return try RoostInstanceLock(at: file)
    }

    init?(at file: URL) throws {
        let fd = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, mode_t(0o600))
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let error = POSIXErrorCode(rawValue: errno) ?? .EIO
            close(fd)
            if error == .EWOULDBLOCK { return nil }
            throw POSIXError(error)
        }
        descriptor = fd
    }

    deinit { close(descriptor) }
}
