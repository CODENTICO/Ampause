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
    private(set) var revision = 0
    private var changeTask: Task<Void, Never>?
    private var failure: UserNotice?
    var errorMessage: String? { failure?.message }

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

    func refresh(for sample: PowerSample?, changingCharge: Bool, observed: EnergyProfiles? = nil) {
        self.changingCharge = changingCharge
        guard let sample else {
            activeSource = nil
            profiles = [:]
            dismissError()
            return
        }
        activeSource = sample.onAdapter ? .adapter : .battery
        if !isApplying, !changingCharge, let observed { profiles = observed }
    }

    func dismissError() { failure = nil }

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
                revision &+= 1
                changeTask = nil
                isApplying = false
                onSelectionChange?()
            }
            let changeError: Error?
            do {
                try await client.set(change)
                changeError = nil
            } catch { changeError = error }
            guard activeSource != nil else { return }
            let updated = await client.read()
            guard activeSource != nil else { return }
            profiles = updated
            if let changeError {
                failure = UserNotice(changeError)
            } else if profiles[change.source]?.selected != change.mode {
                failure = .control(.modeUnconfirmed)
            }
        }
    }
}
