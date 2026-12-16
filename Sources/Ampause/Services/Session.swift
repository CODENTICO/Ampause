import Foundation
import PowerKit
import PowerSystem

// The privileged process connects back to this app for the lifetime of a single
// session. It exits on EOF, including when the UI is force-quit.
actor Session {
    private var channel: Channel?

    func perform(_ command: Command) throws {
        guard let byte = command.byte else { throw ControlError.invalid }
        try send(byte)
    }

    func setEnergyMode(_ change: EnergyModeChange) throws {
        try send(change.byte)
    }

    private func send(_ byte: UInt8) throws {
        if channel == nil {
            let token = UUID()
            channel = try Channel.listen(token: token, expectedUser: 0) {
                try Authorization.launchHelper(token: token)
            }
        }
        guard let channel else { throw ControlError.connection }
        do {
            try channel.send(byte)
            guard let reply = try channel.receive(wait: 12_000) else { throw ControlError.connection }
            if reply != 0 { throw ControlError(rawValue: reply) ?? ControlError.connection }
        } catch {
            if let reason = error as? ControlError, reason == .connection {
                channel.finish()
                self.channel = nil
            }
            throw error
        }
    }
}
