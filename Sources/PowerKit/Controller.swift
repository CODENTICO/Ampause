import Foundation

package final class Controller {
    private enum TemporaryMode {
        case battery(until: Date?)
        case topUp(original: LimitRegisters)

        var endCommand: Command {
            switch self {
            case .battery: .mains
            case .topUp: .cancelFull
            }
        }
    }

    private let device: Hardware
    private let writer: PowerWriter
    private var temporary: TemporaryMode?
    // Independent of the two temporary modes. Keeping a limit needs no polling.
    private var sessionLimit: LimitContext?
    package var needsMonitoring: Bool { temporary != nil }

    package init(_ device: Hardware, waitForAdapter: @escaping () -> Void = { Thread.sleep(forTimeInterval: 0.1) }) {
        self.device = device
        writer = PowerWriter(device: device, waitForAdapter: waitForAdapter)
    }

    package func apply(_ command: Command, now: Date = Date()) throws {
        // Incoming commands restart the socket timeout. Only the matching
        // recovery command can take the place of a regular monitoring pass.
        if let temporary, command != .finish, command != temporary.endCommand {
            try monitor(now: now)
        }
        switch command {
        case .mains:
            try writer.setAdapter(enabled: true)
            if case .battery = temporary { temporary = nil }
        case .battery, .batteryHour:
            let deadline = command == .batteryHour ? now.addingTimeInterval(PowerPolicy.batteryHourSeconds) : nil
            try useBattery(until: deadline)
        case .limit(let percent, let context):
            try setLimit(percent, context: context)
        case .fullOnce:
            let current = try PowerSettings(reading: device)
            let source = try device.battery()
            guard temporary == nil, current.adapterEnabled, source.onAC, source.percent < 100,
                current.thresholds != nil
            else { throw ControlError.inactive }
            try writer.updateLimit(from: current.registers, to: current.registers.disabled)
            temporary = .topUp(original: current.registers)
        case .cancelFull:
            guard case .topUp(let original) = temporary else { throw ControlError.invalid }
            try checkTopUp(original: original, finished: true)
        case .finish: try finish()
        }
    }

    private func setLimit(_ percent: Int, context: LimitContext?) throws {
        guard PowerPolicy.limitRange.contains(percent) else { throw ControlError.invalid }
        _ = try device.battery()
        let current = try PowerSettings(reading: device).registers
        let before: LimitRegisters
        if case .topUp(let paused) = temporary {
            // Only the exit preference can change during a top-up.
            guard current == paused.disabled, context?.expected == paused,
                try context?.target(for: percent) == paused
            else { throw ControlError.invalid }
            before = paused
        } else {
            before = current
        }
        if let context, context.expected != before { throw ControlError.limitChanged }
        let original: LimitRegisters
        if let sessionLimit, sessionLimit.expected == before {
            original = sessionLimit.original
        } else if let context, before.thresholds != nil {
            // Reclaim a limit previously left active by Ampause. When starting
            // from an inactive controller, always use the device's actual bytes.
            original = context.original
        } else {
            original = before
        }
        let change = LimitContext(
            expected: before, original: original, keepOnQuit: context?.keepOnQuit ?? false, holdAt: context?.holdAt)
        let target = try change.target(for: percent)
        try writer.updateLimit(from: before, to: target)
        sessionLimit = LimitContext(expected: target, original: original, keepOnQuit: change.keepOnQuit)
    }

    private func useBattery(until deadline: Date?) throws {
        let current = try PowerSettings(reading: device)
        let source = try device.battery()
        guard temporary == nil, current.adapterEnabled, source.onAC else { throw ControlError.inactive }
        guard source.percent > PowerPolicy.adapterRecoveryLevel else { throw ControlError.low }
        do {
            try writer.setAdapter(enabled: false)
        } catch {
            // If rollback could not be verified, retry recovery on the next pass.
            if error as? ControlError == .rollback || (try? device.read(.adapter)) != 0 {
                temporary = .battery(until: .distantPast)
            }
            throw error
        }
        temporary = .battery(until: deadline)
    }

    package func monitor(now: Date = Date(), exiting: Bool = false) throws {
        if exiting {
            try finish()
            return
        }
        guard let mode = temporary else { return }
        let source = try? device.battery()
        switch mode {
        case .battery(let deadline):
            if (source?.percent ?? 0) <= PowerPolicy.adapterRecoveryLevel
                || (deadline ?? .distantFuture) <= now
            {
                try writer.setAdapter(enabled: true)
                temporary = nil
            } else if (try? PowerSettings.readAdapterEnabled(from: device)) == true {
                temporary = nil
            }
        case .topUp(let original):
            try checkTopUp(original: original, finished: (source?.percent ?? 100) >= 100)
        }
    }

    // Called both before acknowledging Quit and on unexpected disconnect.
    // Clear each obligation only after it succeeds so failed writes can be retried.
    private func finish() throws {
        var adapterError: Error?
        if case .battery = temporary {
            do {
                try writer.setAdapter(enabled: true)
                temporary = nil
            } catch { adapterError = error }
        }
        if case .topUp(let paused) = temporary {
            var target = paused
            if let sessionLimit, sessionLimit.expected == paused, !sessionLimit.keepOnQuit {
                target = sessionLimit.original
            }
            try writer.restoreLimit(target, replacing: paused.disabled)
            temporary = nil
        } else if let sessionLimit, !sessionLimit.keepOnQuit {
            try writer.restoreLimit(sessionLimit.original, replacing: sessionLimit.expected)
        }
        sessionLimit = nil
        if let adapterError { throw adapterError }
    }

    private func checkTopUp(original: LimitRegisters, finished: Bool) throws {
        // A change to either inactive threshold also supersedes the top-up.
        if finished {
            try writer.restoreLimit(original, replacing: original.disabled)
        } else if try PowerSettings.readRegisters(from: device) == original.disabled {
            return
        }
        temporary = nil
    }
}
