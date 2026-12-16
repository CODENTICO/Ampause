/// Performs verified writes and rollback. Mode selection belongs to Controller.
struct PowerWriter {
    let device: Hardware
    let waitForAdapter: () -> Void

    private func program(_ target: Thresholds?) throws {
        // Firmware expects the limit to be inactive while updating both bounds.
        try device.write(0, to: .active)
        if let target {
            try device.write(target.upper, to: .upper)
            try device.write(target.lower, to: .lower)
            try device.write(2, to: .active)
        }
        guard try PowerSettings.readThresholds(from: device) == target else { throw ControlError.verification }
    }

    func setLimit(_ target: Thresholds?) throws {
        let before = try PowerSettings(reading: device).thresholds
        try updateLimit(from: before, to: target)
    }

    func restoreLimitIfInactive(_ original: Thresholds) throws {
        guard try PowerSettings.readThresholds(from: device) == nil else { return }
        try updateLimit(from: nil, to: original)
    }

    private func updateLimit(from before: Thresholds?, to target: Thresholds?) throws {
        guard before != target else { return }
        do {
            try program(target)
        } catch {
            let unchanged = try? PowerSettings.readThresholds(from: device) == before
            if unchanged != true {
                do { try program(before) } catch { throw ControlError.rollback }
            }
            throw error
        }
    }

    func setAdapter(enabled: Bool) throws {
        guard try PowerSettings.readAdapterEnabled(from: device) != enabled else { return }
        do {
            try device.write(enabled ? 0 : 1, to: .adapter)
            guard confirmAdapter(enabled: enabled) else {
                throw enabled ? ControlError.verification : ControlError.batteryUnconfirmed
            }
        } catch {
            // A stale "enabled" reading cannot rule out a delayed switch.
            if !enabled {
                try? device.write(0, to: .adapter)
                guard confirmAdapter(enabled: true) else { throw ControlError.rollback }
            }
            throw error
        }
    }

    private func confirmAdapter(enabled: Bool) -> Bool {
        // The controller and macOS report transitions independently. Poll only
        // reads, and require two matching samples before reporting success.
        let attempts = enabled ? 11 : 41
        var previousMatch = false
        for attempt in 0..<attempts {
            if attempt > 0 { waitForAdapter() }
            let matches =
                (try? PowerSettings.readAdapterEnabled(from: device)) == enabled
                && (enabled || (try? device.battery().onAC) == false)
            if matches && previousMatch { return true }
            previousMatch = matches
        }
        return false
    }
}
