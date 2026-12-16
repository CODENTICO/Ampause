import Foundation
import Observation
import PowerKit

/// Coordinates user actions. Readings and presentation are separate from command state.
@MainActor @Observable
final class ChargeViewModel {
    let preferences: PreferencesViewModel
    let loginItem: LoginItemViewModel
    let readings: ReadingsViewModel
    let modes: EnergyModeViewModel
    @ObservationIgnored var onRefresh: (() -> Void)?
    private let perform: (Command) async throws -> Void

    private(set) var busy = false
    private(set) var paused: Thresholds?
    private(set) var resumeAt: Date?
    private(set) var draft: Int?
    private(set) var choosingTime = false
    private(set) var actionError: String?

    init(
        preferences: PreferencesViewModel = PreferencesViewModel(),
        loginItem: LoginItemViewModel = LoginItemViewModel(),
        power: PowerClient = .live()
    ) {
        self.preferences = preferences
        self.loginItem = loginItem
        readings = ReadingsViewModel(power: power)
        modes = EnergyModeViewModel(client: power.modes)
        perform = power.perform
    }

    var panel: ChargePanelState {
        ChargePanelState(sample: readings.current, busy: busy, paused: paused, resumeAt: resumeAt, draft: draft)
    }

    func refreshAll() {
        dismissError()
        modes.dismissError()
        refresh()
        readings.refreshHealth(force: true)
    }

    func dismissError() { actionError = nil }

    func choose(_ percent: Int) {
        guard readings.current != nil, !panel.limitLocked, Command.limit(percent).byte != nil else { return }
        draft = percent == panel.limit ? nil : percent
        choosingTime = false
        dismissError()
    }

    func toggleDischargeOptions() {
        guard panel.controls == .options, panel.canDischarge else { return }
        choosingTime.toggle()
    }

    func confirmLimit() {
        guard let draft, !panel.limitLocked else { return }
        apply(.limit(draft))
    }

    func resetDraft() {
        draft = nil
        choosingTime = false
    }

    func refresh() {
        readings.refresh(pending: busy)
        modes.refresh(for: readings.current, changingCharge: busy)
        onRefresh?()
        guard let current = readings.current else {
            resetDraft()
            return
        }
        guard !busy else { return }
        if current.settings.adapterEnabled { resumeAt = nil }
        if current.settings.thresholds != nil { paused = nil }
        if !panel.canDischarge { choosingTime = false }
        if draft == panel.limit { draft = nil }
    }

    func apply(_ command: Command) {
        guard !busy, !modes.isApplying, let previous = readings.current?.settings else { return }
        if command == .fullOnce && !panel.canTopUp { return }
        busy = true
        modes.refresh(for: readings.current, changingCharge: true)
        dismissError()
        resetDraft()
        Task {
            defer {
                busy = false
                refresh()
            }
            do {
                try await perform(command)
                readings.didApply(command)
                switch command {
                case .batteryHour: resumeAt = Date().addingTimeInterval(PowerPolicy.batteryHourSeconds)
                case .fullOnce: paused = previous.thresholds
                case .cancelFull: paused = nil
                default: break
                }
            } catch {
                actionError = userMessage(for: error)
            }
        }
    }
}
