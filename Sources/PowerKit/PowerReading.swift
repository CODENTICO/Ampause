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
    package let chargingMW: Int?

    package init(updated: Date, load: LoadSample?, chargingMW: Int?) {
        self.updated = updated
        self.load = load
        self.chargingMW = chargingMW
    }
}
