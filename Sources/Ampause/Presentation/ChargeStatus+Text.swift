import PowerKit

extension ChargeStatus {
    var title: String {
        switch self {
        case .discharging: return localized("Discharging")
        case .full: return localized("Fully Charged")
        case .limitReached: return localized("Charge Limit Reached")
        case .idle: return localized("Not Charging")
        case .starting, .charging(nil): return localized("Charging")
        case .charging(let power?):
            let watts = power < 1_000 ? "<1" : String((power + 500) / 1_000)
            return localized("Charging · \(watts) W")
        }
    }
}
