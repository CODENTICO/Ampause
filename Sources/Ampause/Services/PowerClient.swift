import Foundation
import IOKit.ps
import PowerKit
import PowerSystem

@MainActor
struct EnergyModeClient {
    var read: () -> EnergyProfiles
    var set: (EnergyModeChange) async throws -> Void
}

/// All power I/O used by the panel. A single client owns one authorization session.
@MainActor
struct PowerClient {
    var battery: () throws -> Battery
    var settings: () throws -> PowerSettings
    var telemetry: () -> PowerReading?
    var timeRemaining: () -> TimeInterval
    var capacity: @Sendable () -> Int?
    var modes: EnergyModeClient
    var perform: (Command) async throws -> Void

    func read() throws -> PowerSample {
        let source = try battery()
        let settings = try settings()
        let seconds = source.onAC && settings.adapterEnabled ? -2 : timeRemaining()
        return PowerSample(source: source, settings: settings, telemetry: telemetry(), systemSeconds: seconds)
    }

    static func live() -> Self {
        let session = Session()
        return Self(
            battery: Battery.read,
            settings: { try PowerSettings(reading: MacHardware()) },
            telemetry: PowerReading.read,
            timeRemaining: { IOPSGetTimeRemainingEstimate() },
            capacity: { HealthReport.read() },
            modes: EnergyModeClient(read: EnergyModeReader.read, set: { try await session.setEnergyMode($0) }),
            perform: { try await session.perform($0) }
        )
    }
}
