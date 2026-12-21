import Foundation
import PowerKit
import PowerSystem

// The privileged process connects back to this app for the lifetime of a single
// session. It exits on EOF, including when the UI is force-quit.
actor Session {
    private var channel: Channel?
    private var disconnected = false

    func perform(_ command: Command) throws {
        if command == .finish, channel == nil {
            if disconnected { throw ControlError.connection }
            return
        }
        try send { try $0.send(command: command) }
    }

    func setEnergyMode(_ change: EnergyModeChange) throws {
        try send { try $0.send(change.byte) }
    }

    private func send(_ request: (Channel) throws -> Void) throws {
        if channel == nil {
            let token = UUID()
            channel = try Channel.listen(token: token, expectedUser: 0) {
                try Authorization.launchHelper(token: token)
            }
            disconnected = false
        }
        guard let channel else { throw ControlError.connection }
        do {
            try request(channel)
            guard let reply = try channel.receive(wait: 12_000) else { throw ControlError.connection }
            if reply != 0 { throw ControlError(rawValue: reply) ?? ControlError.connection }
        } catch {
            if let reason = error as? ControlError, reason == .connection {
                channel.finish()
                self.channel = nil
                disconnected = true
            }
            throw error
        }
    }
}
