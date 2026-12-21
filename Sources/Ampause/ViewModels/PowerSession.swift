import Foundation
import Observation
import PowerKit

/// Serializes changes to the controller and drains outstanding work before exit.
@MainActor @Observable
final class PowerSession {
    private enum SessionState {
        case idle
        case performing(Task<Void, Never>)
        case confirming
        case finishing
    }

    let readings: ReadingsViewModel
    let modes: EnergyModeViewModel
    let limits: ChargeLimitManager
    private let refreshes: PowerRefresh
    private let perform: (Command) async throws -> PowerCommandResult
    private var state = SessionState.idle
    private var temporary: TemporaryMode?
    private var interrupted: TemporaryMode?
    private var failure: UserNotice?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored var didInterruptMode: (() -> Void)?
    @ObservationIgnored var didRefresh: ((Result<PowerSnapshot, Error>) -> Void)?
    @ObservationIgnored var willApply: ((Command) -> Void)?

    init(power: PowerClient, preferences: PreferencesViewModel) {
        readings = ReadingsViewModel(power: power)
        modes = EnergyModeViewModel(client: power.modes)
        limits = ChargeLimitManager(preferences: preferences)
        refreshes = PowerRefresh(source: power.source)
        perform = power.perform
        power.events.onDisconnect = { [weak self] in self?.disconnected() }
    }

    private func disconnected() {
        generation &+= 1
        let wasMonitoring = temporary != nil
        if let temporary { interrupted = temporary }
        temporary = nil
        limits.interrupted()
        failure = .control(.connection)
        clearRefreshFeedback()
        if case .finishing = state { return }
        if !busy { refresh() }
        if wasMonitoring { didInterruptMode?() }
    }

    var busy: Bool {
        if case .idle = state { return false }
        return true
    }

    var availableSample: PowerSample? { busy || modes.isApplying ? nil : readings.current }
    var actionError: String? { failure?.message }

    var paused: Thresholds? {
        guard case .topUp(let original) = temporary else { return nil }
        return original.thresholds
    }

    var resumeAt: Date? {
        guard case .battery(let deadline) = temporary else { return nil }
        return deadline
    }

    func clearRefreshFeedback() {
        refreshes.hideFeedback()
        readings.clearRefreshFeedback()
    }

    func dismissError() { failure = nil }

    func refresh(health: PowerRefresh.Health = .none) {
        let pending: Bool
        switch state {
        case .idle, .confirming: pending = false
        case .performing, .finishing: pending = true
        }
        let revision = modes.revision
        refreshes.request(pending: pending, health: health) { [weak self] result, health in
            guard let self else { return }
            if case .confirming = state { state = .idle }
            let previous = readings.current?.onAdapter
            readings.accept(result)
            var profiles: EnergyProfiles?
            if case .success(.sample(_, let observed)) = result, revision == modes.revision { profiles = observed }
            modes.refresh(for: readings.current, changingCharge: busy, observed: profiles)
            if !busy, let current = readings.current {
                reconcile(current, reconnected: previous == false && current.onAdapter)
            }
            didRefresh?(result)
            if health != .none { readings.refreshHealth(force: health != .visible) }
            if health == .menu, !busy, actionError == nil { readings.showRefreshFeedback() }
        }
    }

    // A replacement session has no record of the old helper's temporary mode.
    // Reconnecting alone cannot confirm restoration, even on a successful quit.
    private func checkRecovery(adapter: Bool?, registers: LimitRegisters?) {
        switch interrupted {
        case .battery where adapter == true: interrupted = nil
        case .topUp(let original) where registers != nil && registers != original.disabled: interrupted = nil
        default: break
        }
    }

    private func reconcile(_ current: PowerSample, reconnected: Bool) {
        checkRecovery(adapter: current.settings.adapterEnabled, registers: current.settings.registers)
        let resumed = paused != nil && current.settings.thresholds == paused
        switch temporary {
        case .battery where current.settings.adapterEnabled: temporary = nil
        case .topUp(let original) where current.settings.registers != original.disabled: temporary = nil
        default: break
        }
        do {
            submit(
                try limits.reconcile(
                    current, paused: paused,
                    resumed: resumed || reconnected, changingMode: modes.isApplying))
        } catch { failure = UserNotice(error) }
    }

    func submit(_ request: ChargeLimitManager.Request?) {
        guard let request else { return }
        submit(request.command, reason: request.reason)
    }

    func submit(_ command: Command, reason: ChargeLimitManager.Reason = .user) {
        guard availableSample != nil else { return }
        refreshes.cancel()
        modes.refresh(for: readings.current, changingCharge: true)
        if reason != .hold {
            dismissError()
            willApply?(command)
        }
        let started = generation
        state = .performing(
            Task {
                defer {
                    if case .performing = state {
                        state = .confirming
                        refresh()
                    }
                }
                do {
                    let result = try await perform(command)
                    guard generation == started else { throw ControlError.connection }
                    try result.verify(command)
                    if case .topUp = temporary, result.temporary == nil { limits.resumeHold() }
                    temporary = result.temporary
                    if case .limit(let percent, let context?) = command {
                        if try limits.confirm(percent, context: context, reason: reason, result: result) {
                            readings.didApply(command)
                        }
                    } else {
                        readings.didApply(command)
                    }
                } catch {
                    limits.failed(reason)
                    failure = UserNotice(error)
                }
            })
    }

    func prepareToQuit() async throws {
        let previous = state
        state = .finishing
        refreshes.cancel()
        modes.refresh(for: readings.current, changingCharge: true)
        if case .performing(let task) = previous { await task.value }
        await modes.waitForChange()
        do {
            let result = try await perform(.finish)
            try result.verify(.finish)
            checkRecovery(adapter: result.adapterEnabled, registers: result.registers)
            guard interrupted == nil else { throw ControlError.connection }
            try limits.verifyExit(readings.current)
        } catch {
            state = .idle
            refresh()
            throw error
        }
    }
}
