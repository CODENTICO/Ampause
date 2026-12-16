import Foundation

package enum ChargeStatus: Equatable, Sendable {
    case discharging, full, limitReached, starting, idle
    case charging(milliwatts: Int?)

    package var isCharging: Bool {
        switch self {
        case .starting, .charging: return true
        default: return false
        }
    }
}

package struct ChargeMonitor {
    package init() {}

    package private(set) var status: ChargeStatus = .idle
    private var requestedLimit: Int?
    private var requestedAt = Date.distantPast
    private static let powerWait: TimeInterval = 65

    // Only a verified user request can start the indicator. Background readings
    // inside the controller's restart band cannot start it on their own.
    package mutating func didApply(_ command: Command, now: Date = Date()) {
        switch command {
        case .fullOnce: requestedLimit = 100
        case .limit(let percent): requestedLimit = percent
        default:
            requestedLimit = nil
            return
        }
        requestedAt = now
    }

    package mutating func update(
        _ source: Battery, settings: PowerSettings?, reading: PowerReading?, now: Date = Date()
    ) {
        let power = reading.flatMap { sample -> Int? in
            guard sample.updated >= requestedAt, (0...150).contains(now.timeIntervalSince(sample.updated)),
                let milliwatts = sample.chargingMW, milliwatts > 0
            else { return nil }
            return milliwatts
        }
        if !source.onAC || settings?.adapterEnabled == false {
            status = .discharging
        } else if source.percent == 100 {
            status = .full
        } else if let limit = settings?.thresholds?.upper, source.percent >= limit {
            status = .limitReached
        } else if source.charging, let power {
            status = .charging(milliwatts: power)
        } else if let requestedLimit, settings?.limit == requestedLimit, source.percent < requestedLimit,
            (0..<Self.powerWait).contains(now.timeIntervalSince(requestedAt))
        {
            // macOS may publish the charging flag and wattage in separate updates.
            status = .starting
            return
        } else {
            status = source.charging ? .charging(milliwatts: nil) : .idle
        }
        requestedLimit = nil
    }
}
