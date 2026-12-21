import Foundation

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

    package init(updated: Date, load: LoadSample?, chargingMW: Int?) {
        self.init(updated: updated, load: load, batteryMW: chargingMW, adapterMW: nil)
    }

    package init(updated: Date, load: LoadSample?, batteryMW: Int?, adapterMW: Int?) {
        self.updated = updated
        self.load = load
        self.batteryMW = batteryMW.flatMap { (-300_000...300_000).contains($0) ? $0 : nil }
        self.adapterMW = adapterMW.flatMap { (0...300_000).contains($0) ? $0 : nil }
    }
}
