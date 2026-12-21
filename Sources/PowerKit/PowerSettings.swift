package struct Battery: Equatable, Sendable {
    package let percent: Int
    package let onAC: Bool
    package let charging: Bool

    package init(percent: Int, onAC: Bool, charging: Bool) {
        self.percent = percent
        self.onAC = onAC
        self.charging = charging
    }

    package func onAdapter(with settings: PowerSettings?) -> Bool {
        onAC && settings?.adapterEnabled != false
    }

    package var canSwitchToBattery: Bool { percent > PowerPolicy.adapterRecoveryLevel }

    package func canTopUp(with settings: PowerSettings) -> Bool {
        onAdapter(with: settings) && percent < 100 && settings.thresholds != nil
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

    package static func limit(_ percent: Int) throws -> Thresholds? {
        guard PowerPolicy.limitRange.contains(percent) else { throw ControlError.invalid }
        return percent == PowerPolicy.noLimit
            ? nil : try Thresholds(upper: percent, lower: percent - PowerPolicy.restartGap)
    }

    // Holding a higher charge must never raise the restart threshold.
    package func holding(at level: Int?) throws -> Self {
        guard let level else { return self }
        guard level > upper, level <= 100 else { throw ControlError.invalid }
        return try Self(upper: level, lower: lower)
    }
}

/// A disabled limit still has two stored register values. Only the active
/// state requires an ordered pair. Never accept values the bridge cannot restore.
package struct LimitRegisters: Equatable, Sendable {
    package let upper: Int
    package let lower: Int
    package private(set) var thresholds: Thresholds?
    package var active: Int { thresholds == nil ? 0 : 2 }

    package init(active: Int, upper: Int, lower: Int) throws {
        guard active == 0 || active == 2, (0...100).contains(upper), (0...100).contains(lower)
        else { throw ControlError.unsupported }
        self.upper = upper
        self.lower = lower
        thresholds = active == 2 ? try Thresholds(upper: upper, lower: lower) : nil
    }

    package init(_ thresholds: Thresholds) {
        upper = thresholds.upper
        lower = thresholds.lower
        self.thresholds = thresholds
    }

    package var disabled: Self {
        var result = self
        result.thresholds = nil
        return result
    }

}

package struct PowerSettings: Equatable, Sendable {
    package let registers: LimitRegisters
    package var thresholds: Thresholds? { registers.thresholds }
    package let adapterEnabled: Bool
    package let firmwareCharge: Int?
    package var limit: Int { thresholds?.upper ?? PowerPolicy.noLimit }

    package func holdLevel(for limit: Int, source: Battery, discharge: Bool) -> Int? {
        let level = firmwareCharge ?? source.percent
        guard !discharge, limit < PowerPolicy.noLimit, level > limit else { return nil }
        return level
    }

    package init(reading device: Hardware) throws {
        registers = try Self.readRegisters(from: device)
        adapterEnabled = try Self.readAdapterEnabled(from: device)
        firmwareCharge = device.firmwareCharge()
    }

    static func readRegisters(from device: Hardware) throws -> LimitRegisters {
        try LimitRegisters(active: device.read(.active), upper: device.read(.upper), lower: device.read(.lower))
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
