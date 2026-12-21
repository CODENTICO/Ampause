import Foundation
import IOKit
import PowerKit

extension PowerReading {
    // BatteryPower is signed. While discharging the registry can expose a
    // negative value as an unsigned 64-bit number. Never use adapter wattage.
    static func batteryPower(batteryMW: Int64?, voltageMV: Int64?, currentMA: Int64?) -> Int? {
        if let batteryMW {
            return (-300_000...300_000).contains(batteryMW) ? Int(batteryMW) : nil
        }
        guard let voltageMV, (3_000...25_000).contains(voltageMV),
            let currentMA, (-30_000...30_000).contains(currentMA)
        else { return nil }
        let power = voltageMV * currentMA / 1_000
        return (-300_000...300_000).contains(power) ? Int(power) : nil
    }

    static func read() -> Self? {
        let device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard device != 0 else { return nil }
        defer { IOObjectRelease(device) }

        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(device, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        guard let timestamp = property("UpdateTime") as? NSNumber else { return nil }
        let updated = Date(timeIntervalSince1970: timestamp.doubleValue)
        let telemetry = property("PowerTelemetryData") as? [String: Any]
        let voltage = property("Voltage") as? NSNumber
        var load: LoadSample?
        if let total = telemetry?["AccumulatedSystemLoad"] as? NSNumber,
            let count = telemetry?["SystemLoadAccumulatorCount"] as? NSNumber,
            let remaining = property("AppleRawCurrentCapacity") as? NSNumber, let voltage
        {
            load = LoadSample(
                remainingMAh: remaining.doubleValue, voltageMV: voltage.doubleValue,
                accumulatedLoad: total.int64Value, count: count.int64Value, updated: updated)
        }
        let battery = telemetry?["BatteryPower"] as? NSNumber
        let current = battery == nil ? property("InstantAmperage") as? NSNumber : nil
        let input = telemetry?["SystemPowerIn"] as? NSNumber
        let power = batteryPower(
            batteryMW: battery?.int64Value, voltageMV: voltage?.int64Value,
            currentMA: current?.int64Value)
        // SystemLoad excludes power flowing into the battery. Neither adapter
        // input nor battery output alone represents the Mac's consumption.
        let system = telemetry?["SystemLoad"] as? NSNumber
        return Self(
            updated: updated, load: load, batteryMW: power, adapterMW: input?.intValue, systemMW: system?.intValue)
    }
}
