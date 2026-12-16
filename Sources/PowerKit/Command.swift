// Each request is exactly one byte. No caller-supplied key, executable or path
// ever crosses the control channel.
package enum Command: Equatable, Sendable {
    case mains, battery, batteryHour, fullOnce, cancelFull
    case limit(Int)

    package var byte: UInt8? {
        switch self {
        case .mains: 1
        case .battery: 2
        case .batteryHour: 3
        case .fullOnce: 4
        case .cancelFull: 5
        case .limit(let n): PowerPolicy.limitRange.contains(n) ? UInt8(n) : nil
        }
    }

    package init?(byte: UInt8) {
        switch byte {
        case 1: self = .mains
        case 2: self = .battery
        case 3: self = .batteryHour
        case 4: self = .fullOnce
        case 5: self = .cancelFull
        case _ where PowerPolicy.limitRange.contains(Int(byte)): self = .limit(Int(byte))
        default: return nil
        }
    }
}
