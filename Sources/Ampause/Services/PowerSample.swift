import Foundation
import PowerKit

/// All values presented together must come from the same refresh.
struct PowerSample: Sendable {
    let source: Battery
    let settings: PowerSettings
    let telemetry: PowerReading?
    let systemSeconds: TimeInterval

    var onAdapter: Bool { source.onAdapter(with: settings) }
    func holdLevel(for limit: Int, discharge: Bool) -> Int? {
        settings.holdLevel(for: limit, source: source, discharge: discharge)
    }

    func estimate(using meter: inout RuntimeMeter) -> RuntimeEstimate? {
        meter.estimate(onAC: onAdapter, systemSeconds: systemSeconds, sample: telemetry?.load)
    }
}
