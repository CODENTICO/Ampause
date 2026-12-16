import Foundation

package final class Controller {
    private enum TemporaryMode {
        case battery(until: Date?)
        case topUp(original: Thresholds)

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
    package var needsMonitoring: Bool { temporary != nil }

    package init(_ device: Hardware, waitForAdapter: @escaping () -> Void = { Thread.sleep(forTimeInterval: 0.1) }) {
        self.device = device
        writer = PowerWriter(device: device, waitForAdapter: waitForAdapter)
    }

    package func apply(_ command: Command, now: Date = Date()) throws {
        // Incoming commands restart the socket timeout. Only the matching
        // recovery command can take the place of a regular monitoring pass.
        if let temporary, command != temporary.endCommand {
            try monitor(now: now)
        }
        switch command {
        case .mains:
            try writer.setAdapter(enabled: true)
            if case .battery = temporary { temporary = nil }
        case .battery, .batteryHour:
            let deadline = command == .batteryHour ? now.addingTimeInterval(PowerPolicy.batteryHourSeconds) : nil
            try useBattery(until: deadline)
        case .limit(let percent):
            guard PowerPolicy.limitRange.contains(percent) else { throw ControlError.invalid }
            if case .topUp = temporary { throw ControlError.invalid }
            // The battery can disappear while the user authorizes the helper.
            _ = try device.battery()
            try writer.setLimit(percent == 100 ? nil : Thresholds(upper: percent, lower: percent - 2))
        case .fullOnce:
            let current = try PowerSettings(reading: device)
            let source = try device.battery()
            guard temporary == nil, current.adapterEnabled, source.onAC, source.percent < 100,
                let original = current.thresholds
            else { throw ControlError.inactive }
            try writer.setLimit(nil)
            temporary = .topUp(original: original)
        case .cancelFull:
            guard case .topUp(let original) = temporary else { throw ControlError.invalid }
            try checkTopUp(original: original, finished: true)
        }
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
        guard let mode = temporary else { return }
        let source = try? device.battery()
        switch mode {
        case .battery(let deadline):
            if exiting || (source?.percent ?? 0) <= PowerPolicy.adapterRecoveryLevel
                || (deadline ?? .distantFuture) <= now
            {
                try writer.setAdapter(enabled: true)
                temporary = nil
            } else if (try? PowerSettings.readAdapterEnabled(from: device)) == true {
                temporary = nil
            }
        case .topUp(let original):
            try checkTopUp(original: original, finished: exiting || (source?.percent ?? 100) >= 100)
        }
    }

    private func checkTopUp(original: Thresholds, finished: Bool) throws {
        // A new active limit supersedes the one saved at the start of the top-up.
        if finished {
            try writer.restoreLimitIfInactive(original)
        } else if (try? PowerSettings.readThresholds(from: device)) == nil {
            return
        }
        temporary = nil
    }
}
