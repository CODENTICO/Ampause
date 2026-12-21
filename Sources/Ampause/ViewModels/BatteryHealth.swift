import Foundation
import Observation

@MainActor @Observable
final class BatteryHealth {
    private let read: @Sendable () -> Int?
    @ObservationIgnored private var nextCheck = Date.distantPast
    @ObservationIgnored private var task: Task<Void, Never>?
    private(set) var maximumCapacity: Int?

    init(read: @escaping @Sendable () -> Int?) {
        self.read = read
    }

    func refresh(force: Bool = false) {
        guard task == nil, force || Date() >= nextCheck else { return }
        task = Task { [weak self, read] in
            let value = await Task.detached(priority: .utility, operation: read).value
            guard let self, !Task.isCancelled else { return }
            maximumCapacity = value
            nextCheck = Date().addingTimeInterval(value == nil ? 60 : 3600)
            task = nil
        }
    }

    func waitForRefresh() async {
        await task?.value
    }

    func invalidate() {
        task?.cancel()
        task = nil
        maximumCapacity = nil
        nextCheck = .distantPast
    }
}
