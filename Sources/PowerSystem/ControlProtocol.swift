import Foundation
import PowerKit

package enum PowerRequest: Equatable {
    case command(Command)
    case energy(EnergyModeChange)
}

/// The helper speaks first. An older peer can never interpret a version
/// byte as a power command. Both sides validate before accepting requests.
extension Channel {
    private static let magic: UInt8 = 0xA7
    private static let version: UInt8 = 1

    package func startHelper() throws {
        try sendGreeting()
        try checkGreeting()
    }

    package func startClient() throws {
        try checkGreeting()
        try sendGreeting()
    }

    func sendGreeting() throws {
        try send(Self.magic)
        try send(Self.version)
    }

    func checkGreeting() throws {
        guard try receive(wait: 5_000) == Self.magic, try receive(wait: 1_000) == Self.version
        else { throw ControlError.connection }
    }

    package func send(request: PowerRequest) throws {
        switch request {
        case .command(let command): try send(command: command)
        case .energy(let change): try send(change.byte)
        }
    }

    package func receiveRequest(wait: Int32) throws -> PowerRequest? {
        guard let byte = try receive(wait: wait) else { return nil }
        if let command = try command(startingWith: byte) { return .command(command) }
        if let change = EnergyModeChange(byte: byte) { return .energy(change) }
        throw ControlError.invalid
    }

    package func send(reply: Result<PowerCommandResult, ControlError>) throws {
        switch reply {
        case .failure(let reason): try send(reason.rawValue)
        case .success(let result):
            let payload = try result.payload()
            try send(0)
            for byte in payload { try send(byte) }
        }
    }

    package func receiveReply() throws -> PowerCommandResult {
        guard let status = try receive(wait: 12_000) else { throw ControlError.connection }
        if status != 0 { throw ControlError(rawValue: status) ?? .connection }
        var bytes = [UInt8]()
        for _ in 0..<PowerCommandResult.payloadSize {
            guard let byte = try receive(wait: 1_000) else { throw ControlError.connection }
            bytes.append(byte)
        }
        // A malformed frame invalidates the connection, unlike an error
        // returned by a helper that is still monitoring the session.
        guard let result = try? PowerCommandResult(payload: bytes) else { throw ControlError.connection }
        return result
    }
}

// Fixed-size success payload. Three register bytes, adapter, mode, two
// top-up bounds and a big-endian timestamp in seconds since the reference date.
extension PowerCommandResult {
    static let payloadSize = 15
    private enum Mode: UInt8 { case idle, battery, timedBattery, topUp }

    func payload() throws -> [UInt8] {
        let fields: [UInt8] = registers.map { [UInt8($0.active), UInt8($0.upper), UInt8($0.lower)] } ?? [255, 0, 0]
        let adapter: UInt8 = adapterEnabled.map { $0 ? 1 : 0 } ?? 255
        let mode: Mode
        var upper: UInt8 = 0
        var lower: UInt8 = 0
        var timestamp: UInt64 = 0
        switch temporary {
        case nil: mode = .idle
        case .battery(nil): mode = .battery
        case .battery(let date?):
            mode = .timedBattery
            timestamp = date.timeIntervalSinceReferenceDate.bitPattern
        case .topUp(let original):
            guard let pair = original.thresholds else { throw ControlError.invalid }
            mode = .topUp
            upper = UInt8(pair.upper)
            lower = UInt8(pair.lower)
        }
        let bytes = withUnsafeBytes(of: timestamp.bigEndian) { Array($0) }
        return fields + [adapter, mode.rawValue, upper, lower] + bytes
    }

    init(payload bytes: [UInt8]) throws {
        guard bytes.count == Self.payloadSize, let mode = Mode(rawValue: bytes[4]) else { throw ControlError.invalid }
        let registers: LimitRegisters?
        if bytes[0] == 255 {
            guard bytes[1] == 0, bytes[2] == 0 else { throw ControlError.invalid }
            registers = nil
        } else {
            registers = try LimitRegisters(active: Int(bytes[0]), upper: Int(bytes[1]), lower: Int(bytes[2]))
        }
        let adapter: Bool?
        switch bytes[3] {
        case 0, 1: adapter = bytes[3] == 1
        case 255: adapter = nil
        default: throw ControlError.invalid
        }
        let timestamp = bytes[7...].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        guard mode == .timedBattery || timestamp == 0,
            mode == .topUp || (bytes[5] == 0 && bytes[6] == 0)
        else { throw ControlError.invalid }
        let temporary: TemporaryMode?
        switch mode {
        case .idle: temporary = nil
        case .battery: temporary = .battery(until: nil)
        case .timedBattery:
            let seconds = Double(bitPattern: timestamp)
            guard seconds.isFinite, seconds >= Date.distantPast.timeIntervalSinceReferenceDate,
                seconds <= Date.distantFuture.timeIntervalSinceReferenceDate
            else { throw ControlError.invalid }
            temporary = .battery(until: Date(timeIntervalSinceReferenceDate: seconds))
        case .topUp:
            let original = try LimitRegisters(active: 2, upper: Int(bytes[5]), lower: Int(bytes[6]))
            temporary = .topUp(original: original)
        }
        self.init(registers: registers, adapterEnabled: adapter, temporary: temporary)
    }
}
