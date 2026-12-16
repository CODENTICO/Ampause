import Darwin
import Foundation
import IOKit
import PowerKit

/// pmset reports capabilities only for the active supply. Query IOKit for each
/// supply separately, without changing either preference to test support.
package enum EnergyModeReader {
    private typealias CopyPreferences = @convention(c) () -> Unmanaged<CFDictionary>?
    private typealias FeatureAvailable = @convention(c) (CFString, CFString) -> Bool

    // These optional IOKit functions are not declared in the public SDK.
    // If macOS removes either one, charge control must still work.
    private static let api: (CopyPreferences, FeatureAvailable)? = {
        guard let handle = dlopen(nil, RTLD_LAZY) else { return nil }
        defer { dlclose(handle) }
        guard let copy = dlsym(handle, "IOPMCopyPMPreferences"),
            let check = dlsym(handle, "IOPMFeatureIsAvailable")
        else { return nil }
        return (unsafeBitCast(copy, to: CopyPreferences.self), unsafeBitCast(check, to: FeatureAvailable.self))
    }()

    package static func read() -> EnergyProfiles {
        guard let (copy, available) = api,
            let prefs = copy()?.takeRetainedValue() as? [String: Any]
        else { return [:] }
        var result: EnergyProfiles = [:]
        for source in EnergySource.allCases {
            let name = source == .battery ? kIOPSBatteryPowerValue : kIOPSACPowerValue
            guard let settings = prefs[name] as? [String: Any] else { continue }
            result[source] = profile(
                settings: settings,
                supportsLow: available("LowPowerMode" as CFString, name as CFString),
                supportsHigh: available("HighPowerMode" as CFString, name as CFString))
        }
        return result
    }

    static func profile(settings: [String: Any], supportsLow: Bool, supportsHigh: Bool) -> EnergyProfile? {
        // On three-mode Macs LowPowerMode contains the entire 0/1/2 selection.
        guard let value = settings["LowPowerMode"] as? Int, let raw = UInt8(exactly: value),
            let selected = EnergyMode(rawValue: raw)
        else { return nil }
        return EnergyProfile(selected: selected, supportsLow: supportsLow, supportsHigh: supportsHigh)
    }
}
