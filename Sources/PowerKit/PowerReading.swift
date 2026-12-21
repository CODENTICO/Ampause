import Foundation

/// The registry can repeat a snapshot across several source notifications.
/// A cumulative counter sampled at the switch can be a baseline, but an
/// instantaneous wattage from that second is ambiguous.
struct PowerSampleWindow {
    static let maxAge: TimeInterval = 150
    private(set) var onAdapter: Bool?
    private(set) var startedAt = Date.distantPast

    @discardableResult
    mutating func observe(onAdapter: Bool, now: Date, discardInitial: Bool = false) -> Bool {
        let changed = self.onAdapter.map { $0 != onAdapter } ?? discardInitial
        if changed { startedAt = now }
        self.onAdapter = onAdapter
        return changed
    }

    func contains(_ timestamp: Date, now: Date) -> Bool {
        timestamp >= startedAt && (0...Self.maxAge).contains(now.timeIntervalSince(timestamp))
    }
}

package struct LoadSample: Equatable, Sendable {
    package let remainingMAh: Double
    package let voltageMV: Double
    package let accumulatedLoad: Int64
    package let count: Int64
    package let updated: Date

    package init(remainingMAh: Double, voltageMV: Double, accumulatedLoad: Int64, count: Int64, updated: Date) {
        self.remainingMAh = remainingMAh
        self.voltageMV = voltageMV
        self.accumulatedLoad = accumulatedLoad
        self.count = count
        self.updated = updated
    }
}

package struct PowerReading: Equatable, Sendable {
    package let updated: Date
    package let load: LoadSample?
    // Positive into the battery, negative out of the battery.
    package let batteryMW: Int?
    package let adapterMW: Int?
    package let systemMW: Int?

    package init(updated: Date, load: LoadSample?, chargingMW: Int?) {
        self.init(updated: updated, load: load, batteryMW: chargingMW, adapterMW: nil)
    }

    package init(updated: Date, load: LoadSample?, batteryMW: Int?, adapterMW: Int?, systemMW: Int? = nil) {
        self.updated = updated
        self.load = load
        self.batteryMW = batteryMW.flatMap { (-300_000...300_000).contains($0) ? $0 : nil }
        self.adapterMW = adapterMW.flatMap { (0...300_000).contains($0) ? $0 : nil }
        self.systemMW = systemMW.flatMap { (1...300_000).contains($0) ? $0 : nil }
    }
}
