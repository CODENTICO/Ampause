import Darwin
import Foundation
import PowerKit
import SMCBridge

package final class Channel {
    private var descriptor: Int32
    private var monitor: DispatchSourceRead?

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

    // Only the app watches its idle socket. A nonblocking peek never consumes a
    // pending reply. The cancellation handler owns the fd until callbacks drain.
    package func watchDisconnect(_ notify: @escaping @Sendable () -> Void) throws {
        guard descriptor >= 0, monitor == nil else { throw ControlError.connection }
        let fd = descriptor
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .global(qos: .utility))
        source.setEventHandler {
            var byte: UInt8 = 0
            let count = recv(fd, &byte, 1, MSG_PEEK | MSG_DONTWAIT)
            if count == 0 || (count < 0 && errno != EWOULDBLOCK && errno != EINTR) {
                notify()
            }
        }
        source.setCancelHandler { close(fd) }
        monitor = source
        source.activate()
    }

    package func exchange(_ request: PowerRequest) throws -> PowerCommandResult {
        monitor?.suspend()
        defer { monitor?.resume() }
        try send(request: request)
        return try receiveReply()
    }

    package func finish() {
        guard descriptor >= 0 else { return }
        if let monitor {
            monitor.cancel()
            self.monitor = nil
        } else {
            close(descriptor)
        }
        descriptor = -1
    }

    func send(_ byte: UInt8) throws {
        var value = byte
        guard write(descriptor, &value, 1) == 1 else { throw ControlError.connection }
    }

    func send(command: Command) throws {
        guard let byte = command.byte else { throw ControlError.invalid }
        switch command {
        case .limit(let percent, let context):
            guard let context else { throw ControlError.invalid }
            _ = try context.target(for: percent)
            try send(byte)
            for value in context.bytes { try send(value) }
        case .fullOnce(let expected):
            guard let expected else { throw ControlError.invalid }
            try send(byte)
            try send(UInt8(expected.upper))
            try send(UInt8(expected.lower))
        default: try send(byte)
        }
    }

    /// A truncated or invalid payload terminates the session. Never interpret
    /// the remaining bytes as a separate power request.
    func command(startingWith byte: UInt8) throws -> Command? {
        guard let command = Command(byte: byte) else { return nil }
        if case .fullOnce = command {
            guard let upper = try receive(wait: 1_000), let lower = try receive(wait: 1_000)
            else { throw ControlError.connection }
            guard let pair = try? Thresholds(upper: Int(upper), lower: Int(lower)) else { throw ControlError.invalid }
            return .fullOnce(expected: pair)
        }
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

    func receive(wait: Int32) throws -> UInt8? {
        guard descriptor >= 0 else { throw ControlError.connection }
        var reader = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
        var value: UInt8 = 0
        let result = poll(&reader, 1, wait)
        if result == 0 { return nil }
        guard result > 0, read(descriptor, &value, 1) == 1 else { throw ControlError.connection }
        return value
    }
}
