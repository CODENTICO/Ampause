import Observation
import PowerKit

/// Decides when a stored preference can be adopted or reapplied. Only a
/// confirmed command changes the saved target or its restoration snapshot.
@MainActor @Observable
final class ChargeLimitManager {
    enum Reason: Equatable {
        case user, launch, hold
        case discharge(Bool)
    }

    struct Request {
        let command: Command
        let reason: Reason
    }

    private enum Launch { case idle, waiting, failed, retrying }
    private enum Hold { case idle, recheck, failed }

    private let preferences: PreferencesViewModel
    private var launch = Launch.idle
    private var hold = Hold.idle
    private var managed: LimitContext?

    init(preferences: PreferencesViewModel) { self.preferences = preferences }

    var launchFailed: Bool { launch == .failed || launch == .retrying }

    private var selected: SavedLimit? {
        guard let saved = preferences.savedLimit, managed?.expected.thresholds == saved.applied else { return nil }
        return saved
    }

    func begin() {
        preferences.prepareLimitMigration()
        launch = .waiting
    }

    // The old helper no longer owns the limit. Keep the saved snapshot for
    // explicit retry, without an automatic authorization prompt on the next poll.
    func interrupted() {
        managed = nil
        hold = .idle
        launch = preferences.savedLimit == nil ? .idle : .failed
    }

    func retry() {
        if hold == .failed { hold = .recheck }
        if launchFailed { launch = .retrying }
    }

    func forgetInactiveLimit() {
        preferences.savedLimit = nil
        launch = .idle
    }

    func verifyExit(_ sample: PowerSample?) throws {
        if launchFailed, !preferences.keepLimitOnQuit, let saved = preferences.savedLimit,
            sample?.settings.thresholds == saved.applied
        {
            throw ControlError.rollback
        }
    }

    func reconcile(_ sample: PowerSample, paused: Thresholds?, resumed: Bool, changingMode: Bool) throws -> Request? {
        if launch == .waiting || launch == .retrying {
            guard !changingMode else { return nil }
            launch = .idle
            return try restore(sample)
        }

        // Follow natural discharge down to the cap without chasing fluctuations.
        guard !preferences.dischargeToLimit, paused == nil, let saved = selected,
            sample.settings.thresholds == saved.applied
        else {
            hold = .idle
            return nil
        }
        guard hold != .failed else { return nil }
        if resumed { resumeHold() }
        guard !changingMode else { return nil }
        let next = sample.holdLevel(for: saved.target.upper, discharge: false)
        let lower = saved.holdAt.map { (next ?? saved.target.upper) < $0 } ?? false
        guard hold == .recheck || lower else { return nil }
        hold = .idle
        guard sample.onAdapter || next == nil, next != saved.holdAt else { return nil }
        return request(saved.target.upper, sample: sample, reason: .hold)
    }

    private func restore(_ sample: PowerSample) throws -> Request? {
        let current = sample.settings.registers
        preferences.migrateLegacyLimit(current.thresholds)
        guard let saved = preferences.savedLimit else { return nil }
        guard current.thresholds == nil || current == saved.original || current.thresholds == saved.applied else {
            throw ControlError.limitChanged
        }
        if current.thresholds == saved.applied, preferences.keepLimitOnQuit,
            sample.holdLevel(for: saved.target.upper, discharge: preferences.dischargeToLimit) == saved.holdAt
        {
            managed = LimitContext(expected: current, original: saved.original ?? current.disabled, keepOnQuit: true)
            return nil
        }
        return request(saved.target.upper, sample: sample, reason: .launch)
    }

    func changePersistence(_ enabled: Bool, sample: PowerSample, paused: Thresholds?) -> Request? {
        guard enabled != preferences.keepLimitOnQuit else { return nil }
        let current = paused.map(LimitRegisters.init) ?? sample.settings.registers
        let percent: Int
        if let saved = preferences.savedLimit, current.thresholds == saved.applied {
            percent = saved.target.upper
        } else if managed?.expected == current {
            percent = current.thresholds?.upper ?? PowerPolicy.noLimit
        } else {
            preferences.keepLimitOnQuit = enabled
            return nil
        }
        return request(percent, sample: sample, paused: paused, keep: enabled)
    }

    func changeDischarge(_ enabled: Bool, sample: PowerSample) -> Request? {
        guard enabled != preferences.dischargeToLimit else { return nil }
        guard let saved = selected, sample.settings.thresholds == saved.applied else {
            preferences.dischargeToLimit = enabled
            return nil
        }
        return request(saved.target.upper, sample: sample, reason: .discharge(enabled))
    }

    func request(
        _ percent: Int, sample: PowerSample, paused: Thresholds? = nil, keep: Bool? = nil,
        reason: Reason = .user
    ) -> Request {
        let current = paused.map(LimitRegisters.init) ?? sample.settings.registers
        let original: LimitRegisters
        if let managed, managed.expected == current {
            original = managed.original
        } else if let saved = preferences.savedLimit, current.thresholds == saved.applied {
            // Legacy adoption can only disable the observed pair, never guess old bounds.
            original = saved.original ?? current.disabled
        } else {
            original = current
        }
        let discharge: Bool
        if case .discharge(let enabled) = reason {
            discharge = enabled
        } else {
            discharge = preferences.dischargeToLimit
        }
        let level = paused == nil ? sample.holdLevel(for: percent, discharge: discharge) : selected?.holdAt
        let context = LimitContext(
            expected: current, original: original,
            keepOnQuit: keep ?? preferences.keepLimitOnQuit, holdAt: level)
        return Request(command: .limit(percent, context: context), reason: reason)
    }

    func resumeHold() {
        if hold != .failed { hold = .recheck }
    }

    func confirm(_ percent: Int, context: LimitContext, reason: Reason, result: PowerCommandResult) throws -> Bool {
        let target: LimitRegisters
        if case .topUp(let original) = result.temporary {
            target = original
        } else if let registers = result.registers {
            target = registers
        } else {
            throw ControlError.verification
        }
        let saved = try Thresholds.limit(percent).map {
            SavedLimit(target: $0, original: context.original, applied: target.thresholds)
        }
        managed = LimitContext(expected: target, original: context.original, keepOnQuit: context.keepOnQuit)
        preferences.savedLimit = saved
        preferences.keepLimitOnQuit = context.keepOnQuit
        if case .discharge(let enabled) = reason { preferences.dischargeToLimit = enabled }
        hold = .idle
        launch = .idle
        return context.expected != target
    }

    func failed(_ reason: Reason) {
        if reason == .launch { launch = .failed }
        if reason == .hold { hold = .failed }
    }
}
