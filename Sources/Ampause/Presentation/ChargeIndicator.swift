import AppKit
import PowerKit

enum ChargeIndicator: Equatable {
    case neutral, charging, lowBattery, lowPower, adapterPower, drainingOnAC

    init(level: Int?, status: ChargeStatus, lowPower: Bool, enabled: Bool) {
        guard enabled, let level else {
            self = .neutral
            return
        }
        if status.isCharging {
            self = .charging
        } else if level <= PowerPolicy.adapterRecoveryLevel {
            self = .lowBattery
        } else if case .drainingOnAC = status {
            self = .drainingOnAC
        } else if status == .adapterPower {
            self = .adapterPower
        } else {
            self = lowPower ? .lowPower : .neutral
        }
    }

    var title: String? {
        switch self {
        case .neutral: nil
        case .charging: localized("Charging")
        case .drainingOnAC: localized("Discharging with Adapter Connected")
        case .adapterPower: localized("On AC Power")
        case .lowBattery: localized("Low Battery")
        case .lowPower: localized("Low Power")
        }
    }

    func color(dark: Bool) -> NSColor? {
        let base: NSColor
        switch self {
        case .neutral: return nil
        case .adapterPower: base = .systemGreen
        case .charging: base = .systemYellow
        case .drainingOnAC: base = .systemOrange
        case .lowBattery: base = .systemRed
        case .lowPower:
            base = dark ? .systemYellow : .systemYellow.blended(withFraction: 0.6, of: .systemOrange) ?? .systemYellow
        }
        // Use deeper shades on light backgrounds for both the bolt and the battery fill.
        if dark { return base }
        let shade: CGFloat = self == .lowBattery ? 0.16 : 0.26
        return base.blended(withFraction: shade, of: .black) ?? base
    }
}

extension ChargeViewModel {
    var chargeIndicator: ChargeIndicator {
        ChargeIndicator(
            level: readings.current?.source.percent, status: readings.status,
            lowPower: modes.isLowPower, enabled: preferences.colorIndicator)
    }
}
