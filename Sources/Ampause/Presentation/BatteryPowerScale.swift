import Foundation

/// A signed axis with a tick at zero. Choose the tightest round grid with
/// three to five intervals and some room above and below measured peaks.
struct BatteryPowerScale {
    let ticks: [Double]

    init?(readings: [Double]) {
        guard let low = readings.min(), let high = readings.max() else { return nil }
        let below = max(0, -low * 1.08)
        let above = max(0, high * 1.08)
        guard below + above > 0 else {
            ticks = [-1, 0, 1]
            return
        }
        let target = max(0.1, (above + below) / 5)
        let unit = pow(10, floor(log10(target)))
        var best: [Double] = []
        var width = Double.infinity
        for factor in [1.0, 1.5, 2, 2.5, 3, 4, 5, 10, 15, 20, 25] {
            let step = factor * unit
            guard step >= target else { continue }
            let lower = Int(ceil(below / step))
            let upper = Int(ceil(above / step))
            let count = lower + upper
            guard count <= 5, best.isEmpty || count >= 3, Double(count) * step < width else { continue }
            width = Double(count) * step
            best = (-lower...upper).map { Double($0) * step }
        }
        ticks = best
    }

    static func label(_ watts: Double, signed: Bool = false) -> String {
        let magnitude = abs(watts).formatted(
            .number.precision(.fractionLength(0...(abs(watts) < 1 ? 2 : 1))).locale(
                Locale(identifier: interfaceLanguage)))
        let sign = watts < 0 ? "−" : (signed && watts > 0 ? "+" : "")
        return localized("\(sign + magnitude) W")
    }
}
