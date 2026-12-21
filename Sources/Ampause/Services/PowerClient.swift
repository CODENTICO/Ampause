import Foundation
import PowerKit

@MainActor
struct EnergyModeClient {
    var read: () async -> EnergyProfiles
    var set: (EnergyModeChange) async throws -> Void
}

@MainActor
final class ConnectionEvents {
    var onDisconnect: (() -> Void)?
    func disconnected() { onDisconnect?() }
}

/// All power I/O used by the panel. A single client owns one authorization session.
@MainActor
struct PowerClient {
    enum Source {
        case immediate(PowerInputs)
        case background((Bool) async throws -> PowerSnapshot)
    }

    var source: Source
    var health: @Sendable () -> HealthReport?
    var modes: EnergyModeClient
    var perform: (Command) async throws -> PowerCommandResult

    var events = ConnectionEvents()

    static func live() -> Self {
        let events = ConnectionEvents()
        let session = Session(events: events)
        let reader = PowerReader()
        return Self(
            source: .background { try await reader.read(pending: $0) },
            health: { HealthReport.read() },
            modes: EnergyModeClient(read: { await reader.profiles() }, set: { try await session.setEnergyMode($0) }),
            perform: { try await session.perform($0) }, events: events
        )
    }
}
