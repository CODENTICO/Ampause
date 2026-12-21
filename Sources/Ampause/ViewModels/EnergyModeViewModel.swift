import Foundation
import Observation
import PowerKit

@MainActor @Observable
final class EnergyModeViewModel {
    private let client: EnergyModeClient
    private var profiles: EnergyProfiles = [:]
    private var activeSource: EnergySource?
    private var changingCharge = false
    @ObservationIgnored var onSelectionChange: (() -> Void)?
    private(set) var isApplying = false
    private var changeTask: Task<Void, Never>?
    private(set) var errorMessage: String?

    init(client: EnergyModeClient) { self.client = client }

    private var activeMode: EnergyMode? { activeSource.flatMap { profiles[$0]?.selected } }
    var isLowPower: Bool { activeMode == .low }
    var currentTitle: String { activeMode?.title ?? "—" }

    var groups: [EnergyModeGroup] {
        guard let activeSource else { return [] }
        let other: EnergySource = activeSource == .adapter ? .battery : .adapter
        return [activeSource, other].compactMap { source in
            profiles[source].map { EnergyModeGroup(id: source, profile: $0) }
        }
    }

    func refresh(for sample: PowerSample?, changingCharge: Bool) {
        self.changingCharge = changingCharge
        guard let sample else {
            activeSource = nil
            profiles = [:]
            dismissError()
            return
        }
        activeSource = sample.onAdapter ? .adapter : .battery
        if !isApplying && !changingCharge { profiles = client.read() }
    }

    func dismissError() { errorMessage = nil }

    func waitForChange() async {
        await changeTask?.value
    }

    func select(_ choice: EnergyModeChoice) {
        // Keep the original target even if the user unplugs during authorization.
        let change = choice.change
        guard !isApplying, !changingCharge, let profile = profiles[change.source],
            profile.choices.contains(change.mode), profile.selected != change.mode
        else { return }
        dismissError()
        isApplying = true
        changeTask = Task {
            defer {
                changeTask = nil
                isApplying = false
                onSelectionChange?()
            }
            do {
                try await client.set(change)
                guard activeSource != nil else { return }
                profiles = client.read()
                guard profiles[change.source]?.selected == change.mode else { throw ControlError.modeUnconfirmed }
            } catch {
                guard activeSource != nil else { return }
                profiles = client.read()
                errorMessage = userMessage(for: error)
            }
        }
    }
}
