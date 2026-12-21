/// Performs verified writes and rollback. Mode selection belongs to Controller.
struct PowerWriter {
    let device: Hardware
    let waitForAdapter: () -> Void

    private func program(_ target: LimitRegisters) throws {
        // Firmware expects the limit to be inactive while updating both bounds.
        try device.write(0, to: .active)
        guard try device.read(.active) == 0 else { throw ControlError.verification }
        if try device.read(.upper) != target.upper {
            try device.write(target.upper, to: .upper)
        }
        if try device.read(.lower) != target.lower {
            try device.write(target.lower, to: .lower)
        }
        if target.active == 2 {
            // Never enable a partial pair if firmware silently ignored a write.
            guard try PowerSettings.readRegisters(from: device) == target.disabled else {
                throw ControlError.verification
            }
            try device.write(2, to: .active)
        }
        guard try PowerSettings.readRegisters(from: device) == target else { throw ControlError.verification }
    }

    func restoreLimit(_ original: LimitRegisters, replacing expected: LimitRegisters) throws {
        guard try PowerSettings.readRegisters(from: device) == expected else { return }
        try updateLimit(from: expected, to: original)
    }

    func updateLimit(from before: LimitRegisters, to target: LimitRegisters) throws {
        guard before != target else { return }
        guard try PowerSettings.readRegisters(from: device) == before else { throw ControlError.limitChanged }
        do {
            try program(target)
        } catch {
            let unchanged = try? PowerSettings.readRegisters(from: device) == before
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
