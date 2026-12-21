import Foundation
import PowerKit
import PowerSystem

// The privileged process connects back to this app for the lifetime of a single
// session. It exits on EOF, including when the UI is force-quit.
actor Session {
    private let events: ConnectionEvents
    private let connect: @Sendable (UUID) throws -> Channel
    private var connection: (id: UUID, channel: Channel)?
    private var disconnected = false

    init(events: ConnectionEvents, connect: @escaping @Sendable (UUID) throws -> Channel = Session.authorizedChannel) {
        self.events = events
        self.connect = connect
    }

    private static func authorizedChannel(_ token: UUID) throws -> Channel {
        try Channel.listen(token: token, expectedUser: 0) {
            try Authorization.launchHelper(token: token)
        }
    }

    func perform(_ command: Command) async throws -> PowerCommandResult {
        if command == .finish, connection == nil {
            if disconnected { throw ControlError.connection }
            return .idle
        }
        return try await send(.command(command))
    }

    func setEnergyMode(_ change: EnergyModeChange) async throws {
        _ = try await send(.energy(change))
    }

    private func send(_ request: PowerRequest) async throws -> PowerCommandResult {
        if connection == nil {
            let token = UUID()
            let channel = try connect(token)
            try channel.startClient()
            try channel.watchDisconnect { [weak self] in
                Task { await self?.lostConnection(token) }
            }
            connection = (token, channel)
            disconnected = false
        }
        guard let connection else { throw ControlError.connection }
        do {
            let reply = try connection.channel.exchange(request)
            if request == .command(.finish) {
                try reply.verify(.finish)
                self.connection = nil
                connection.channel.finish()
            }
            return reply
        } catch {
            if error as? ControlError == .connection { await lostConnection(connection.id) }
            throw error
        }
    }

    // EOF can race a failed command, normal termination or a replacement session.
    private func lostConnection(_ id: UUID) async {
        guard let connection, connection.id == id else { return }
        self.connection = nil
        connection.channel.finish()
        disconnected = true
        await events.disconnected()
    }
}
