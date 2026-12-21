import Foundation
import Observation

@MainActor @Observable
final class StatisticsViewModel {
    private static let preference = "recordBatteryHistory"
    private let store: BatteryHistoryStore?
    private let defaults: UserDefaults?
    let recorder: HistoryRecorder?
    @ObservationIgnored private weak var health: BatteryHealth?
    @ObservationIgnored private var attemptedReport: Date?
    @ObservationIgnored private var acceptReportsFrom = Date.distantPast
    @ObservationIgnored private var prepared = false
    @ObservationIgnored private var hasSample = false
    @ObservationIgnored private var visible = false
    @ObservationIgnored private var preparation: Task<Void, Never>?
    @ObservationIgnored private var loader: Task<Void, Never>?

    private(set) var recording: Bool
    private(set) var history: BatteryHistory?
    private(set) var preparationFailed = false
    private(set) var readFailed = false
    private(set) var loading = false
    var query = HistoryQuery() {
        didSet {
            if query.period != oldValue.period || query.days != oldValue.days {
                query.healthPeriod = query.period == .day ? .month : .selected
            }
            if query != oldValue {
                history = nil
                reload()
            }
        }
    }

    init(store: BatteryHistoryStore? = nil, defaults: UserDefaults? = nil) {
        self.store = store
        self.defaults = defaults
        recorder = store.map(HistoryRecorder.init)
        recording = defaults?.object(forKey: Self.preference) as? Bool ?? true
        recorder?.onChange = { [weak self] in self?.reload() }
    }

    static func live() -> StatisticsViewModel {
        StatisticsViewModel(store: .local(), defaults: .standard)
    }

    func start(health: BatteryHealth) {
        guard store != nil else { return }
        self.health = health
        health.onReport = { [weak self] report, started in
            guard let self, started >= acceptReportsFrom else { return }
            accept(report, now: started)
        }
        if recording { prepare() }
    }

    private func prepare() {
        guard let store, preparation == nil, !prepared else { return }
        preparation = Task(priority: .utility) { [weak self] in
            do {
                let date = try await store.lastHealthDate()
                guard let self, !Task.isCancelled else { return }
                if attemptedReport == nil { attemptedReport = date }
                prepared = true
                preparationFailed = false
                if recording, hasSample { refreshHealthIfDue(now: Date()) }
            } catch {
                guard !Task.isCancelled else { return }
                self?.preparationFailed = true
            }
            self?.preparation = nil
        }
    }

    func setRecording(_ value: Bool) {
        guard value != recording else { return }
        recording = value
        acceptReportsFrom = Date()
        defaults?.set(value, forKey: Self.preference)
        interrupt()
        if value { prepare() }
    }

    func clear() {
        guard let recorder, !recorder.clearing else { return }
        interrupt()
        acceptReportsFrom = Date()
        preparation?.cancel()
        preparation = nil
        preparationFailed = false
        prepared = true
        attemptedReport = nil
        loader?.cancel()
        history = nil
        loading = visible
        recorder.clear()
    }

    func interrupt() {
        recorder?.interrupt()
        hasSample = false
    }

    func observe(_ point: ChargeRecord) {
        guard health != nil, recording, recorder?.record(point) == true else { return }
        hasSample = true
        refreshHealthIfDue(now: point.time)
    }

    private func refreshHealthIfDue(now: Date) {
        // Reuse the panel's report and its in-flight request. If the panel stays
        // closed all day, request one report on an existing poll, never on a timer.
        guard prepared, attemptedReport.map({ Calendar.current.isDate(now, inSameDayAs: $0) }) != true else { return }
        attemptedReport = now
        health?.refresh(force: true)
    }

    func accept(_ report: HealthReport, now: Date) {
        guard recording, let recorder, !recorder.clearing else { return }
        attemptedReport = now
        recorder.record(HealthRecord(time: now, report: report))
    }

    func setVisible(_ value: Bool) {
        guard visible != value else { return }
        visible = value
        if value {
            reload()
        } else {
            loader?.cancel()
            history = nil
            loading = false
        }
    }

    func reload(now: Date? = nil) {
        guard visible, let store else { return }
        loader?.cancel()
        loading = true
        loader = Task(priority: .utility) { [weak self, query, recorder] in
            await recorder?.waitForWrites()
            guard !Task.isCancelled else { return }
            do {
                let snapshot = try await store.history(query, now: now ?? Date())
                guard !Task.isCancelled else { return }
                self?.history = snapshot
                self?.readFailed = false
            } catch {
                guard !Task.isCancelled else { return }
                self?.history = nil
                self?.readFailed = true
            }
            self?.loading = false
        }
    }

    func retryRead() {
        if preparationFailed { prepare() }
        reload()
    }

    func waitForRefresh() async {
        await preparation?.value
        await recorder?.waitForWrites()
        await loader?.value
    }
}
