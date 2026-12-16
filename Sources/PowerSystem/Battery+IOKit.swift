import Foundation
import IOKit.ps
import PowerKit

extension Battery {
    package static func read() throws -> Self {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else { throw ControlError.batteryData }
        let descriptions = sources.compactMap {
            IOPSGetPowerSourceDescription(snapshot, $0)?.takeUnretainedValue() as? [String: Any]
        }
        guard descriptions.count == sources.count else { throw ControlError.batteryData }
        return try read(from: descriptions)
    }

    // A UPS or accessory must never stand in for the built-in battery.
    static func read(from descriptions: [[String: Any]]) throws -> Self {
        var failure = ControlError.batteryMissing
        for info in descriptions where info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType {
            if info[kIOPSIsPresentKey] as? Bool == false { continue }
            failure = .batteryData
            guard info[kIOPSIsPresentKey] as? Bool == true,
                info[kIOPSInternalFailureKey] as? Bool != true,
                let percent = info[kIOPSCurrentCapacityKey] as? Int, (0...100).contains(percent),
                let state = info[kIOPSPowerSourceStateKey] as? String,
                state == kIOPSACPowerValue || state == kIOPSBatteryPowerValue,
                let charging = info[kIOPSIsChargingKey] as? Bool
            else { continue }
            return Self(percent: percent, onAC: state == kIOPSACPowerValue, charging: charging)
        }
        throw failure
    }
}
