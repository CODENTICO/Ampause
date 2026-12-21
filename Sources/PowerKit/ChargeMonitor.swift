import Foundation

package enum ChargeStatus: Equatable, Sendable {
    case discharging, full, limitReached, starting, idle
    case charging(milliwatts: Int?)
    case adapterPower
    case drainingOnAC(milliwatts: Int, mixed: Bool)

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
    // Ignore sensor noise and the small draw of a connected but idle adapter.
    private static let noiseMW = 500

    // Only a verified user request can start the indicator. Background readings
    // inside the controller's restart band cannot start it on their own.
    package mutating func didApply(_ command: Command, now: Date = Date()) {
        requestedAt = now
        switch command {
        case .fullOnce: requestedLimit = 100
        case .limit(let percent, _): requestedLimit = percent
        default:
            requestedLimit = nil
            return
        }
    }

    package mutating func update(
        _ source: Battery, settings: PowerSettings?, reading: PowerReading?, now: Date = Date()
    ) {
        let fresh = reading.flatMap { sample -> PowerReading? in
            guard sample.updated >= requestedAt, (0...150).contains(now.timeIntervalSince(sample.updated))
            else { return nil }
            return sample
        }
        let input = (fresh?.adapterMW ?? 0) >= Self.noiseMW
        let power = fresh?.batteryMW
        if !source.onAC || settings?.adapterEnabled == false {
            status = .discharging
        } else if let power, power <= -Self.noiseMW {
            status = .drainingOnAC(milliwatts: -power, mixed: input)
        } else if let power, power >= Self.noiseMW, source.charging {
            status = .charging(milliwatts: power)
        } else if let power, abs(power) < Self.noiseMW, input, !source.charging {
            status = .adapterPower
        } else if source.percent == 100 {
            status = .full
        } else if let limit = settings?.thresholds?.upper, source.percent >= limit {
            status = .limitReached
        } else if source.charging, let power, power > 0 {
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
