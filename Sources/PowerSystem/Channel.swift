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

    package func send(command: Command) throws {
        guard let byte = command.byte else { throw ControlError.invalid }
        if case .limit(let percent, let context) = command {
            guard let context else { throw ControlError.invalid }
            _ = try context.target(for: percent)
            try send(byte)
            for value in context.bytes { try send(value) }
        } else {
            try send(byte)
        }
    }

    /// A truncated or invalid payload terminates the session. Never interpret
    /// the remaining bytes as a separate power request.
    package func command(startingWith byte: UInt8) throws -> Command? {
        guard let command = Command(byte: byte) else { return nil }
        guard case .limit(let percent, _) = command else { return command }
        var bytes = [UInt8]()
        for _ in 0..<LimitContext.byteCount {
            guard let value = try receive(wait: 1_000) else { throw ControlError.connection }
            bytes.append(value)
        }
        let context = try LimitContext(bytes: bytes)
        _ = try context.target(for: percent)
        return .limit(percent, context: context)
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
