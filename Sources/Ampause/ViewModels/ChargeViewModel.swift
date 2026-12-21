import Foundation
import Observation
import PowerKit

/// Coordinates user actions. Readings and presentation are separate from command state.
@MainActor @Observable
final class ChargeViewModel {
    let preferences: PreferencesViewModel
    let loginItem: LoginItemViewModel
    let updates: UpdateViewModel
    let statistics: StatisticsViewModel
    @ObservationIgnored var openSettings: (() -> Void)?
    @ObservationIgnored var onInterruptedMode: (() -> Void)?
    @ObservationIgnored var onRefresh: (() -> Void)?
    private let session: PowerSession

    var readings: ReadingsViewModel { session.readings }
    var modes: EnergyModeViewModel { session.modes }
    var busy: Bool { session.busy }
    var launchFailed: Bool { session.limits.launchFailed }
    var paused: Thresholds? { session.paused }
    var resumeAt: Date? { session.resumeAt }
    var actionError: String? { session.actionError }

    private(set) var draft: Int?
    private(set) var pendingLimit: Int?
    private(set) var choosingTime = false

    init(
        preferences: PreferencesViewModel = PreferencesViewModel(),
        loginItem: LoginItemViewModel = LoginItemViewModel(),
        power: PowerClient = .live(),
        updates: UpdateViewModel = UpdateViewModel(),
        statistics: StatisticsViewModel = StatisticsViewModel()
    ) {
        self.preferences = preferences
        self.loginItem = loginItem
        self.updates = updates
        self.statistics = statistics
        session = PowerSession(power: power, preferences: preferences)
        session.willApply = { [weak self] command in
            guard let self else { return }
            // Keep the confirmed selection visible even if the panel closes.
            if case .limit(let percent, _) = command, percent == draft { pendingLimit = percent }
            resetDraft()
        }
        session.didInterruptMode = { [weak self] in
            self?.resetDraft()
            self?.onInterruptedMode?()
        }
        session.didRefresh = { [weak self] result in
            guard let self else { return }
            updateSelection()
            switch result {
            case .success(.sample):
                let limit = confirmedLimit
                let ceiling = paused == nil && limit < PowerPolicy.noLimit ? limit : nil
                if let point = readings.historyRecord(limit: ceiling) { statistics.observe(point) }
            case .failure: statistics.interrupt()
            case .success(.batteryPresent): break
            }
        }
    }

    private var confirmedLimit: Int {
        let actual = paused ?? readings.current?.settings.thresholds
        return preferences.savedLimit?.requestedLimit(matching: actual) ?? actual?.upper ?? PowerPolicy.noLimit
    }

    var panel: ChargePanelState {
        ChargePanelState(
            sample: readings.current, busy: busy, paused: paused, resumeAt: resumeAt, draft: pendingLimit ?? draft,
            limit: confirmedLimit)
    }

    func panelDismissed() {
        resetDraft()
        session.clearRefreshFeedback()
    }

    func refreshFromMenu() {
        guard !busy, !modes.isApplying else { return }
        readings.clearRefreshFeedback()
        retry(health: .menu)
    }

    func refreshAll() { retry(health: .force) }

    private func retry(health: PowerRefresh.Health) {
        session.limits.retry()
        dismissError()
        modes.dismissError()
        session.refresh(health: health)
    }

    func dismissError() { session.dismissError() }
    func beginLimitManagement() { session.limits.begin() }
    func prepareToQuit() async throws {
        do {
            try await session.prepareToQuit()
        } catch {
            await statistics.recorder?.waitForWrites()
            throw error
        }
        await statistics.recorder?.waitForWrites()
    }

    func setKeepLimitOnQuit(_ enabled: Bool) {
        guard let sample = session.availableSample else { return }
        session.submit(session.limits.changePersistence(enabled, sample: sample, paused: paused))
    }

    func setDischargeToLimit(_ enabled: Bool) {
        guard paused == nil, let sample = session.availableSample else { return }
        session.submit(session.limits.changeDischarge(enabled, sample: sample))
    }

    var canForgetInactiveLimit: Bool {
        launchFailed && panel.limit == PowerPolicy.noLimit && preferences.savedLimit != nil
    }

    func choose(_ percent: Int) {
        guard readings.current != nil, !panel.limitLocked, PowerPolicy.limitRange.contains(percent) else { return }
        draft = percent == panel.limit && !canForgetInactiveLimit ? nil : percent
        choosingTime = false
        dismissError()
    }

    func toggleDischargeOptions() {
        guard panel.controls == .options, panel.canDischarge else { return }
        choosingTime.toggle()
    }

    func confirmLimit() {
        guard let draft, !panel.limitLocked else { return }
        if draft == PowerPolicy.noLimit && canForgetInactiveLimit {
            // Cancel a saved limit even if authorization to reapply it was declined.
            session.limits.forgetInactiveLimit()
            resetDraft()
            return
        }
        apply(.limit(draft))
    }

    func resetDraft() {
        draft = nil
        choosingTime = false
    }

    func refresh() { session.refresh() }
    func refresh(visible: Bool) { session.refresh(health: visible ? .visible : .none) }

    private func updateSelection() {
        onRefresh?()
        if !busy { pendingLimit = nil }
        guard readings.current != nil else {
            resetDraft()
            return
        }
        guard !busy else { return }
        if !panel.canDischarge { choosingTime = false }
        if draft == panel.limit && !canForgetInactiveLimit { draft = nil }
    }

    func apply(_ command: Command) {
        guard let sample = session.availableSample else { return }
        switch command {
        case .limit(let percent, _):
            session.submit(session.limits.request(percent, sample: sample))
        case .fullOnce:
            guard panel.canTopUp, let expected = sample.settings.thresholds else { return }
            session.submit(.fullOnce(expected: expected))
        default: session.submit(command)
        }
    }
}
