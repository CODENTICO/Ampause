import PowerKit

extension ChargeStatus {
    private static func watts(_ milliwatts: Int) -> String {
        milliwatts < 1_000 ? "<1" : String((milliwatts + 500) / 1_000)
    }

    var headerTitle: String? {
        guard case .charging(.some) = self else { return nil }
        return title
    }

    var adapterTitle: String {
        guard case .drainingOnAC(let power) = self else { return localized("Power Adapter") }
        return localized("AC · \(Self.watts(power)) W drain")
    }

    var title: String {
        switch self {
        case .discharging: return localized("Discharging")
        case .adapterPower: return localized("On AC Power")
        case .drainingOnAC(let power):
            return localized("AC Drain · \(Self.watts(power)) W")
        case .full: return localized("Fully Charged")
        case .limitReached: return localized("Charge Limit Reached")
        case .idle: return localized("Not Charging")
        case .starting, .charging(nil): return localized("Charging")
        case .charging(let power?):
            return localized("Charging · \(Self.watts(power)) W")
        }
    }
}
