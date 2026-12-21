import Foundation
import Observation
import PowerKit

@MainActor @Observable
final class ReadingsViewModel {
    enum RefreshFeedback { case refreshing, updated, capacityUnavailable }

    let health: BatteryHealth
    private var monitor = ChargeMonitor()
    private var meter = RuntimeMeter()

    private(set) var current: PowerSample?
    private var failure: UserNotice?
    var errorMessage: String? { failure?.message }
    private(set) var runtime: RuntimeEstimate?
    private(set) var refreshFeedback: RefreshFeedback?
    @ObservationIgnored private var feedbackTask: Task<Void, Never>?

    init(power: PowerClient) {
        health = BatteryHealth(read: power.health)
    }

    var status: ChargeStatus { monitor.status }
    var onAdapter: Bool { current?.onAdapter == true }
    var capacityText: String { health.maximumCapacity.map { "\($0)%" } ?? "—" }
    var powerSourceTitle: String { onAdapter ? status.adapterTitle : localized("Battery") }
    var capacityRowValue: String {
        switch refreshFeedback {
        case .refreshing: localized("Refreshing…")
        case .updated: localized("Updated") + " · " + capacityText
        case .capacityUnavailable: localized("Unavailable")
        case nil: capacityText
        }
    }

    var runtimeTitle: String { onAdapter ? localized("If Unplugged") : localized("Time Remaining") }
    var runtimeText: String { runtime?.formatted ?? "—" }
    var isCalculatingRuntime: Bool {
        current != nil && runtime == nil && (meter.collecting || !onAdapter)
    }
    var runtimeHelp: String {
        if let runtime { return runtime.explanation }
        return meter.collecting
            ? localized("Measuring power use. This usually takes about a minute. You can close the panel.")
            : localized("Not enough data to estimate battery life.")
    }

    func historyRecord(limit: Int?, now: Date = Date()) -> ChargeRecord? {
        guard let sample = current else { return nil }
        let source: ChargeRecord.Source
        var power = monitor.batteryMW
        switch monitor.status {
        case .charging(let measured):
            source = .charging
            power = measured
        case .drainingOnAC(let measured):
            source = .drain
            power = -measured
        default:
            source = sample.onAdapter ? .adapter : .battery
            if source == .battery, let value = power, value > 0 { power = nil }
        }
        return ChargeRecord(
            time: now, level: sample.source.percent, source: source,
            milliwatts: power, systemMW: monitor.systemMW, limit: limit)
    }

    func didApply(_ command: Command) {
        monitor.didApply(command)
    }

    func resetRuntime() {
        meter = RuntimeMeter()
        runtime = nil
    }

    func accept(_ result: Result<PowerSnapshot, Error>) {
        switch result {
        case .success(.batteryPresent): return
        case .success(.sample(let value, _)):
            monitor.update(value.source, settings: value.settings, reading: value.telemetry)
            runtime = value.estimate(using: &meter)
            failure = nil
            current = value
        case .failure(let error):
            clearRefreshFeedback()
            resetRuntime()
            monitor = ChargeMonitor()
            health.invalidate()
            failure = UserNotice(error)
            current = nil
        }
    }

    func refreshHealth(force: Bool = false) {
        guard current != nil else { return }
        health.refresh(force: force)
    }

    func showRefreshFeedback() {
        guard current != nil else { return }
        refreshFeedback = .refreshing
        feedbackTask = Task { [weak self, health] in
            await health.waitForRefresh()
            guard !Task.isCancelled else { return }
            self?.refreshFeedback = health.maximumCapacity == nil ? .capacityUnavailable : .updated
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            self?.refreshFeedback = nil
            self?.feedbackTask = nil
        }
    }

    func clearRefreshFeedback() {
        feedbackTask?.cancel()
        feedbackTask = nil
        refreshFeedback = nil
    }
}
