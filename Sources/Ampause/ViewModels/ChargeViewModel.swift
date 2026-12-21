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

    private var commandTask: Task<Void, Never>?
    private var quitting = false
    private var awaitingLaunchReading = false
    private(set) var launchFailed = false
    private var managed: LimitContext?
    private var selectedLimit: SavedLimit?
    private var holdUpdateFailed = false
    var busy: Bool { commandTask != nil || quitting }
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
        let actual = paused ?? readings.current?.settings.thresholds
        let selected = selectedLimit?.applied == actual ? selectedLimit?.target.upper : nil
        return ChargePanelState(
            sample: readings.current, busy: busy, paused: paused, resumeAt: resumeAt, draft: draft,
            requestedLimit: selected)
    }

    func refreshAll() {
        holdUpdateFailed = false
        dismissError()
        modes.dismissError()
        if launchFailed { awaitingLaunchReading = true }
        refresh()
        readings.refreshHealth(force: true)
    }

    func dismissError() { actionError = nil }

    // Both interactive and login launches wait for a valid hardware snapshot.
    // A canceled authorization is retried only on an explicit refresh.
    func beginLimitManagement() {
        preferences.prepareLimitMigration()
        awaitingLaunchReading = true
    }

    private func restoreAtLaunch(_ current: LimitRegisters) {
        awaitingLaunchReading = false
        launchFailed = false
        preferences.migrateLegacyLimit(current.thresholds)
        guard let saved = preferences.savedLimit else { return }
        guard current.thresholds == nil || current == saved.original || current.thresholds == saved.applied else {
            actionError = ControlError.limitChanged.message
            return
        }
        if current.thresholds == saved.applied, preferences.keepLimitOnQuit,
            readings.current?.holdLevel(for: saved.target.upper, discharge: preferences.dischargeToLimit)
                == saved.holdAt
        {
            selectedLimit = saved
            return
        }
        submitLimit(saved.target.upper, current: current, keep: preferences.keepLimitOnQuit, launching: true)
    }

    func setKeepLimitOnQuit(_ enabled: Bool) {
        guard !busy, !modes.isApplying, enabled != preferences.keepLimitOnQuit else { return }
        guard let sample = readings.current else { return }
        let current = paused.map(LimitRegisters.init) ?? sample.settings.registers
        if let saved = selectedLimit ?? preferences.savedLimit, current.thresholds == saved.applied {
            submitLimit(saved.target.upper, current: current, keep: enabled)
        } else if let managed, managed.expected == current {
            submitLimit(current.thresholds?.upper ?? 100, current: current, keep: enabled)
        } else {
            preferences.keepLimitOnQuit = enabled
        }
    }

    func setDischargeToLimit(_ enabled: Bool) {
        guard !busy, !modes.isApplying, paused == nil, enabled != preferences.dischargeToLimit,
            let current = readings.current?.settings.registers
        else { return }
        guard let saved = selectedLimit, current.thresholds == saved.applied else {
            preferences.dischargeToLimit = enabled
            return
        }
        submitLimit(saved.target.upper, current: current, keep: preferences.keepLimitOnQuit, discharge: enabled)
    }

    private func submitLimit(
        _ percent: Int, current: LimitRegisters, keep: Bool, launching: Bool = false,
        discharge: Bool? = nil, automatic: Bool = false
    ) {
        let original: LimitRegisters
        if let managed, managed.expected == current {
            original = managed.original
        } else if let saved = preferences.savedLimit, current.thresholds == saved.applied {
            // Legacy adoption can only disable the observed pair, never guess old bounds.
            original = saved.original ?? current.disabled
        } else {
            original = current
        }
        let hold =
            paused == nil
            ? readings.current?.holdLevel(for: percent, discharge: discharge ?? preferences.dischargeToLimit)
            : selectedLimit?.holdAt
        let context = LimitContext(expected: current, original: original, keepOnQuit: keep, holdAt: hold)
        submit(.limit(percent, context: context), launching: launching, discharge: discharge, automatic: automatic)
    }

    // Follow natural discharge down to the requested cap. Never raise a hold
    // in response to ordinary charging or chase a fluctuating percentage.
    private func adjustHold(_ sample: PowerSample, resumed: Bool) {
        guard !busy, !modes.isApplying, !holdUpdateFailed, !preferences.dischargeToLimit,
            paused == nil, let saved = selectedLimit,
            sample.settings.thresholds == saved.applied
        else { return }
        let lowerHold = saved.holdAt.map { sample.controlLevel < $0 } ?? false
        guard resumed || lowerHold else { return }
        guard sample.onAdapter || sample.controlLevel <= saved.target.upper else { return }
        guard sample.holdLevel(for: saved.target.upper, discharge: false) != saved.holdAt else { return }
        submitLimit(
            saved.target.upper, current: sample.settings.registers, keep: preferences.keepLimitOnQuit, automatic: true)
    }

    func prepareToQuit() async throws {
        quitting = true
        modes.refresh(for: readings.current, changingCharge: true)
        await commandTask?.value
        await modes.waitForChange()
        do {
            try await perform(.finish)
            if launchFailed, !preferences.keepLimitOnQuit, let saved = preferences.savedLimit,
                readings.current?.settings.thresholds == saved.applied
            {
                throw ControlError.rollback
            }
        } catch {
            quitting = false
            refresh()
            throw error
        }
    }

    private var canForgetInactiveLimit: Bool {
        launchFailed && panel.limit == 100 && preferences.savedLimit != nil
    }

    func choose(_ percent: Int) {
        guard readings.current != nil, !panel.limitLocked, Command.limit(percent).byte != nil else { return }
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
        if draft == 100 && canForgetInactiveLimit {
            // Cancel a saved limit even if authorization to reapply it was declined.
            preferences.savedLimit = nil
            launchFailed = false
            resetDraft()
            return
        }
        apply(.limit(draft))
    }

    func resetDraft() {
        draft = nil
        choosingTime = false
    }

    func refresh() {
        let previouslyOnAC = readings.current?.onAdapter
        readings.refresh(pending: busy)
        modes.refresh(for: readings.current, changingCharge: busy)
        onRefresh?()
        guard let current = readings.current else {
            resetDraft()
            return
        }
        guard !busy else { return }
        let resumed = paused != nil && current.settings.thresholds != nil
        if current.settings.adapterEnabled { resumeAt = nil }
        if current.settings.thresholds != nil { paused = nil }
        if awaitingLaunchReading {
            restoreAtLaunch(current.settings.registers)
        } else {
            adjustHold(current, resumed: resumed || (previouslyOnAC == false && current.onAdapter))
        }
        if !panel.canDischarge { choosingTime = false }
        if draft == panel.limit && !canForgetInactiveLimit { draft = nil }
    }

    func apply(_ command: Command) {
        guard !busy, !modes.isApplying, let settings = readings.current?.settings else { return }
        if case .limit(let percent, _) = command {
            submitLimit(percent, current: settings.registers, keep: preferences.keepLimitOnQuit)
            return
        }
        submit(command)
    }

    private func submit(_ command: Command, launching: Bool = false, discharge: Bool? = nil, automatic: Bool = false) {
        guard !busy, !modes.isApplying, let previous = readings.current?.settings else { return }
        if command == .fullOnce && !panel.canTopUp { return }
        modes.refresh(for: readings.current, changingCharge: true)
        if !automatic {
            dismissError()
            resetDraft()
        }
        commandTask = Task {
            defer {
                commandTask = nil
                refresh()
            }
            do {
                try await perform(command)
                switch command {
                case .limit(let percent, let context?):
                    let target = try context.target(for: percent)
                    managed = LimitContext(expected: target, original: context.original, keepOnQuit: context.keepOnQuit)
                    selectedLimit = try Thresholds.limit(percent).map {
                        SavedLimit(target: $0, original: context.original, applied: target.thresholds)
                    }
                    preferences.savedLimit = selectedLimit
                    preferences.keepLimitOnQuit = context.keepOnQuit
                    if let discharge { preferences.dischargeToLimit = discharge }
                    holdUpdateFailed = false
                    launchFailed = false
                    if context.expected != target { readings.didApply(command) }
                default: readings.didApply(command)
                }
                switch command {
                case .batteryHour: resumeAt = Date().addingTimeInterval(PowerPolicy.batteryHourSeconds)
                case .fullOnce: paused = previous.thresholds
                default: break
                }
            } catch {
                if launching { launchFailed = true }
                if automatic { holdUpdateFailed = true }
                actionError = userMessage(for: error)
            }
        }
    }
}
