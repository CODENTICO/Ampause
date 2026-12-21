import Foundation
import PowerKit

/// All values presented together must come from the same refresh.
struct PowerSample {
    let source: Battery
    let settings: PowerSettings
    let telemetry: PowerReading?
    let systemSeconds: TimeInterval

    var onAdapter: Bool { source.onAC && settings.adapterEnabled }
    var controlLevel: Int { settings.firmwareCharge ?? source.percent }

    func holdLevel(for limit: Int, discharge: Bool) -> Int? {
        guard !discharge, limit < 100, controlLevel > limit else { return nil }
        return controlLevel
    }

    func estimate(using meter: inout RuntimeMeter) -> RuntimeEstimate? {
        meter.estimate(onAC: onAdapter, systemSeconds: systemSeconds, sample: telemetry?.load)
    }
}
