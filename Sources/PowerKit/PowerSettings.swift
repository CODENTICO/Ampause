package struct Battery: Equatable, Sendable {
    package let percent: Int
    package let onAC: Bool
    package let charging: Bool

    package init(percent: Int, onAC: Bool, charging: Bool) {
        self.percent = percent
        self.onAC = onAC
        self.charging = charging
    }
}

package struct Thresholds: Equatable, Sendable {
    package let lower: Int
    package let upper: Int

    package init(upper: Int, lower: Int) throws {
        guard PowerPolicy.limitRange.contains(upper), (0..<upper).contains(lower) else {
            throw ControlError.unsupported
        }
        self.upper = upper
        self.lower = lower
    }
}

package struct PowerSettings: Equatable, Sendable {
    package let thresholds: Thresholds?
    package let adapterEnabled: Bool
    package var limit: Int { thresholds?.upper ?? 100 }

    package init(reading device: Hardware) throws {
        thresholds = try Self.readThresholds(from: device)
        adapterEnabled = try Self.readAdapterEnabled(from: device)
    }

    static func readThresholds(from device: Hardware) throws -> Thresholds? {
        let active = try device.read(.active)
        let upper = try device.read(.upper)
        let lower = try device.read(.lower)
        guard active == 0 || active == 2 else { throw ControlError.unsupported }
        return active == 2 ? try Thresholds(upper: upper, lower: lower) : nil
    }

    // Restoring external power must remain possible if a charge limit field fails.
    static func readAdapterEnabled(from device: Hardware) throws -> Bool {
        switch try device.read(.adapter) {
        case 0: true
        case 1: false
        default: throw ControlError.unsupported
        }
    }
}
