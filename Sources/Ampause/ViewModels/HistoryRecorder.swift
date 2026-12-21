import Foundation
import Observation

/// Owns the ordered write queue. The last accepted sample is either on disk
/// or still in the queue. Failed writes stay queued until SQLite confirms them.
@MainActor @Observable
final class HistoryRecorder {
    private enum Entry {
        case charge(ChargeRecord)
        case health(HealthRecord)

        func save(to store: BatteryHistoryStore) async throws {
            switch self {
            case .charge(let reading): try await store.save(reading)
            case .health(let reading): try await store.save(reading)
            }
        }
    }

    private static let retryCapacity = 288
    private let store: BatteryHistoryStore
    @ObservationIgnored private var last: ChargeRecord?
    @ObservationIgnored private var queue: [Entry] = []
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored var onChange: (() -> Void)?

    private(set) var writeFailed = false
    private(set) var clearFailed = false
    private(set) var clearing = false

    init(store: BatteryHistoryStore) { self.store = store }

    func interrupt() { last = nil }

    @discardableResult
    func record(_ reading: ChargeRecord) -> Bool {
        guard !clearing else { return false }
        if let last, !writeFailed, !reading.needsRecording(after: last) { return false }
        let point = last == nil ? reading.startingSegment() : reading
        guard append(.charge(point)) else { return false }
        last = point
        return true
    }

    func record(_ report: HealthRecord) {
        guard !clearing else { return }
        _ = append(.health(report))
    }

    private func append(_ entry: Entry) -> Bool {
        // Bound memory during a prolonged disk outage. Mark a discontinuity
        // before resuming if the backlog could no longer accept readings.
        guard !writeFailed || queue.count < Self.retryCapacity else {
            interrupt()
            retryWrites()
            return false
        }
        queue.append(entry)
        retryWrites()
        return true
    }

    func retryWrites() {
        guard pending == nil, !clearing, !queue.isEmpty else { return }
        pending = Task(priority: .utility) {
            do {
                while let entry = queue.first, !clearing {
                    try await entry.save(to: store)
                    queue.removeFirst()
                }
                writeFailed = false
            } catch {
                writeFailed = true
            }
            if !clearing {
                pending = nil
                onChange?()
            }
        }
    }

    // Only an explicit, confirmed user action can initiate or retry deletion.
    func clear() {
        guard !clearing else { return }
        clearing = true
        interrupt()
        let previous = pending
        pending = Task(priority: .utility) {
            await previous?.value
            do {
                try await store.clear()
                queue.removeAll()
                writeFailed = false
                clearFailed = false
            } catch {
                clearFailed = true
            }
            clearing = false
            pending = nil
            if !writeFailed { retryWrites() }
            onChange?()
        }
    }

    func waitForWrites() async {
        while let pending { await pending.value }
    }
}
