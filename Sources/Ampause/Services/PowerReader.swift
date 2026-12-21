import Foundation
import IOKit.ps
import PowerKit
import PowerSystem

enum PowerSnapshot: Sendable {
    case batteryPresent
    case sample(PowerSample, EnergyProfiles)
}

/// One pass over the providers for a single point in time. The CLI uses the
/// same readers directly before entering any UI event loop.
struct PowerInputs {
    var battery: () throws -> Battery
    var settings: () throws -> PowerSettings
    var telemetry: () -> PowerReading?
    var timeRemaining: () -> TimeInterval
    var profiles: () -> EnergyProfiles

    static func live() -> Self {
        Self(
            battery: Battery.read, settings: { try PowerSettings(reading: MacHardware()) },
            telemetry: PowerReading.read, timeRemaining: { IOPSGetTimeRemainingEstimate() },
            profiles: EnergyModeReader.read)
    }

    func read(pending: Bool) throws -> PowerSnapshot {
        let source = try battery()
        // The authorization dialog can outlive a battery. Never sample
        // partially written thresholds while a command is in flight.
        guard !pending else { return .batteryPresent }
        let settings = try settings()
        let seconds = source.onAdapter(with: settings) ? -2 : timeRemaining()
        let sample = PowerSample(source: source, settings: settings, telemetry: telemetry(), systemSeconds: seconds)
        return .sample(sample, profiles())
    }
}

/// Keep synchronous IOKit and SMC calls on one executor outside the UI.
actor PowerReader {
    private let inputs = PowerInputs.live()

    func read(pending: Bool) throws -> PowerSnapshot {
        try Task.checkCancellation()
        return try inputs.read(pending: pending)
    }

    func profiles() -> EnergyProfiles { inputs.profiles() }
}
