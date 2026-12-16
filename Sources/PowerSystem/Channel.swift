import Darwin
import Foundation
import PowerKit
import SMCBridge

package final class Channel {
    private var descriptor: Int32

    private init(descriptor: Int32) { self.descriptor = descriptor }

    deinit { finish() }

    package static func path(_ token: UUID) -> String {
        _PATH_TMP + "ampause-\(token.uuidString).sock"
    }

    package static func listen(token: UUID, expectedUser: uid_t, launch: () throws -> Void) throws -> Channel {
        let name = path(token)
        let listener = session_listen(name)
        guard listener >= 0 else { throw ControlError.connection }
        defer {
            close(listener)
            unlink(name)
        }
        try launch()
        let fd = session_accept(listener, expectedUser, 5000)
        guard fd >= 0 else { throw ControlError.connection }
        return Channel(descriptor: fd)
    }

    package static func connect(token: UUID, user: uid_t, pid: pid_t) throws -> Channel {
        let fd = session_connect(path(token), user, pid)
        guard fd >= 0 else { throw ControlError.connection }
        return Channel(descriptor: fd)
    }

    package func finish() {
        guard descriptor >= 0 else { return }
        close(descriptor)
        descriptor = -1
    }

    package func send(_ byte: UInt8) throws {
        var value = byte
        guard write(descriptor, &value, 1) == 1 else { throw ControlError.connection }
    }

    package func receive(wait: Int32) throws -> UInt8? {
        guard descriptor >= 0 else { throw ControlError.connection }
        var reader = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
        var value: UInt8 = 0
        let result = poll(&reader, 1, wait)
        if result == 0 { return nil }
        guard result > 0, read(descriptor, &value, 1) == 1 else { throw ControlError.connection }
        return value
    }
}
