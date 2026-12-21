// Limit and top-up requests carry fixed-size payloads. No caller-supplied key,
// executable or path ever crosses the control channel.
package enum Command: Equatable, Sendable {
    case mains, battery, batteryHour, cancelFull, finish
    case fullOnce(expected: Thresholds?)
    case limit(Int, context: LimitContext? = nil)

    // The panel requests a top-up. The view model binds the observed thresholds
    // before authorization, and the channel requires them on the wire.
    package static var fullOnce: Self { .fullOnce(expected: nil) }

    package var byte: UInt8? {
        switch self {
        case .mains: 1
        case .battery: 2
        case .batteryHour: 3
        case .fullOnce: 4
        case .cancelFull: 5
        case .finish: 6
        case .limit(let n, _): PowerPolicy.limitRange.contains(n) ? UInt8(n) : nil
        }
    }

    package init?(byte: UInt8) {
        switch byte {
        case 1: self = .mains
        case 2: self = .battery
        case 3: self = .batteryHour
        case 4: self = .fullOnce
        case 5: self = .cancelFull
        case 6: self = .finish
        case _ where PowerPolicy.limitRange.contains(Int(byte)): self = .limit(Int(byte))
        default: return nil
        }
    }
}

/// Expected settings protect against a change while the user is authorizing.
/// Preserve all three fields, even when the previous limit was disabled.
package struct LimitContext: Equatable, Sendable {
    package let expected: LimitRegisters
    package let original: LimitRegisters
    package let keepOnQuit: Bool
    package let holdAt: Int?

    package init(expected: LimitRegisters, original: LimitRegisters, keepOnQuit: Bool, holdAt: Int? = nil) {
        self.expected = expected
        self.original = original
        self.keepOnQuit = keepOnQuit
        self.holdAt = holdAt
    }

    package func target(for percent: Int) throws -> LimitRegisters {
        if let pair = try Thresholds.limit(percent) { return try LimitRegisters(pair.holding(at: holdAt)) }
        guard holdAt == nil else { throw ControlError.invalid }
        // "No Limit" forgets the preference. Restore inactive bounds before
        // discarding their snapshot, including when Keep on Quit is enabled.
        return original.active == 0 ? original : expected.disabled
    }

    package static let byteCount = 8

    package var bytes: [UInt8] {
        [
            UInt8(expected.active), UInt8(expected.upper), UInt8(expected.lower),
            UInt8(original.active), UInt8(original.upper), UInt8(original.lower), keepOnQuit ? 1 : 0,
            UInt8(clamping: holdAt ?? 0),
        ]
    }

    package init(bytes: [UInt8]) throws {
        guard bytes.count == Self.byteCount, bytes[6] <= 1,
            bytes[7] == 0 || PowerPolicy.limitRange.dropFirst().contains(Int(bytes[7]))
        else { throw ControlError.invalid }
        func registers(_ offset: Int) throws -> LimitRegisters {
            guard
                let value = try? LimitRegisters(
                    active: Int(bytes[offset]), upper: Int(bytes[offset + 1]), lower: Int(bytes[offset + 2]))
            else { throw ControlError.invalid }
            return value
        }
        self.init(
            expected: try registers(0), original: try registers(3), keepOnQuit: bytes[6] == 1,
            holdAt: bytes[7] == 0 ? nil : Int(bytes[7]))
    }
}
