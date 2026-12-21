import Foundation

/// Superseded polls, including reads started before a write, cannot publish
/// stale data. Preserve explicit refresh feedback across a newer power event.
@MainActor
final class PowerRefresh {
    enum Health: Int { case none, visible, force, menu }

    private let source: PowerClient.Source
    private var task: Task<Void, Never>?
    private var health = Health.none

    init(source: PowerClient.Source) { self.source = source }

    func hideFeedback() {
        if health == .menu { health = .force }
    }

    func cancel() {
        task?.cancel()
        task = nil
        health = .none
    }

    func request(pending: Bool, health: Health, deliver: @escaping (Result<PowerSnapshot, Error>, Health) -> Void) {
        task?.cancel()
        if health.rawValue > self.health.rawValue { self.health = health }
        func finish(_ result: Result<PowerSnapshot, Error>) {
            let action = self.health
            self.health = .none
            task = nil
            deliver(result, action)
        }
        switch source {
        case .immediate(let inputs):
            finish(Result { try inputs.read(pending: pending) })
        case .background(let read):
            task = Task {
                guard !Task.isCancelled else { return }
                let result: Result<PowerSnapshot, Error>
                do { result = .success(try await read(pending)) } catch { result = .failure(error) }
                guard !Task.isCancelled else { return }
                finish(result)
            }
        }
    }
}
