import Foundation
import Observation

@MainActor @Observable
final class BatteryHealth {
    private let read: @Sendable () -> HealthReport?
    @ObservationIgnored var onReport: ((HealthReport, Date) -> Void)?
    @ObservationIgnored private var nextCheck = Date.distantPast
    @ObservationIgnored private var task: Task<Void, Never>?
    private var report: HealthReport?
    var maximumCapacity: Int? { report?.capacity }
    var cycleCount: Int? { report?.cycles }

    init(read: @escaping @Sendable () -> HealthReport?) {
        self.read = read
    }

    func refresh(force: Bool = false) {
        guard task == nil, force || Date() >= nextCheck else { return }
        let started = Date()
        task = Task { [weak self, read] in
            let value = await Task.detached(priority: .utility, operation: read).value
            guard let self, !Task.isCancelled else { return }
            report = value
            if let value { onReport?(value, started) }
            nextCheck = Date().addingTimeInterval(value?.capacity == nil ? 60 : 3600)
            task = nil
        }
    }

    func waitForRefresh() async {
        await task?.value
    }

    func invalidate() {
        task?.cancel()
        task = nil
        report = nil
        nextCheck = .distantPast
    }
}
