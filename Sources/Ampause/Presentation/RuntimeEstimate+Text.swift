import Foundation
import PowerKit

extension RuntimeEstimate {
    var formatted: String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return localized("≈ \(rest) min") }
        if rest == 0 { return localized("≈ \(hours) hr") }
        return localized("≈ \(hours) hr \(rest) min")
    }

    var explanation: String {
        guard let averageWatts else { return localized("macOS estimate based on current power use.") }
        let watts = averageWatts.formatted(.number.precision(.fractionLength(1)))
        let period = Int((interval / 60).rounded())
        return localized(
            "Average power over the last \(period) min was \(watts) W. This estimate assumes power use stays the same.")
    }
}
