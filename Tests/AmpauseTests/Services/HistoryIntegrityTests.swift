import Foundation
import SQLite3
import Testing

@testable import Ampause

private let origin = Date(timeIntervalSince1970: 1_800_000_000)

private func databaseFixture(_ url: URL, sql: String) throws {
    var db: OpaquePointer?
    try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
}

@MainActor @Test func historyRetainsSubsecondEventsAndBreaksAcrossMigration() async throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appending(path: "history.sqlite")
    try databaseFixture(
        file,
        sql: """
            CREATE TABLE charge(time INTEGER PRIMARY KEY, level INTEGER NOT NULL, source INTEGER NOT NULL,
                power INTEGER, ceiling INTEGER, interrupted INTEGER NOT NULL, systemMW INTEGER);
            INSERT INTO charge VALUES(1800000000,70,2,20000,80,1,7100);
            """)
    let store = BatteryHistoryStore(file: file)
    let writer = HistoryRecorder(store: store)
    let first = origin.addingTimeInterval(180.125)
    let second = origin.addingTimeInterval(180.75)
    writer.record(ChargeRecord(time: first, level: 71, source: .charging, limit: 80))
    writer.record(ChargeRecord(time: second, level: 71, source: .charging, milliwatts: 20_000, limit: 80))
    writer.record(ChargeRecord(time: second, level: 71, source: .adapter, milliwatts: 0, limit: 80))
    await writer.waitForWrites()
    let reopened = BatteryHistoryStore(file: file)
    let h = try await reopened.history(HistoryQuery(), now: origin.addingTimeInterval(180.875))
    #expect(h.points.map(\.time) == [origin, first, second, second])
    #expect(h.points.map(\.startsSegment) == [true, true, false, false])
    #expect(h.points.first?.reading.systemMW == 7100)
    #expect(h.points.last?.source == .adapter)
    #expect(h.usage.adapter == 0.625)
    #expect(h.usage.sessions == 2)
}

@MainActor @Test func historySeparatesPowerGapsAndWeightsMeasuredTime() async throws {
    let store = BatteryHistoryStore()
    let writer = HistoryRecorder(store: store)
    func add(_ offset: Double, _ battery: Int?, _ system: Int?) {
        writer.record(
            ChargeRecord(
                time: origin.addingTimeInterval(offset), level: 60,
                source: offset == 300 ? .adapter : .charging, milliwatts: battery, systemMW: system))
    }
    add(0, 20_000, 12_000)
    add(60, nil, 12_000)
    add(120, 40_000, 12_000)
    add(180, 40_000, nil)
    add(240, 40_000, 10_000)
    add(300, 0, 10_000)
    await writer.waitForWrites()
    let h = try await store.history(HistoryQuery(), now: origin.addingTimeInterval(301))
    #expect(h.points.map(\.watts) == [20, nil, 40, 40, 40, 0])
    #expect(h.points.map(\.systemWatts) == [12, 12, 12, nil, 10, 10])
    #expect(h.usage.averageWatts == 35)
    #expect(h.usage.adapter == 300 && h.usage.sessions == 1)
    let chart = StatisticsChartData(charge: h)
    let flow = try #require(chart.plots.first { $0.metric == .flow })
    let mac = try #require(chart.plots.first { $0.metric == .consumption })
    #expect(flow.vertices.first?.isolated == true)
    #expect(mac.vertices.first?.isolated == false)
    #expect(mac.vertices.first?.series != mac.vertices.last?.series)
}

@Test func historyCountsChargingAcrossExactStartOnce() {
    for shift in [-1.0, 0, 1] {
        let span = DateInterval(start: origin.addingTimeInterval(shift), duration: 3600)
        var history = BatteryHistory(interval: span, healthInterval: span)
        for offset in [-300.0, 0, 300] {
            history.add(ChargeRecord(time: origin.addingTimeInterval(offset), level: 50, source: .charging))
        }
        #expect(history.usage.sessions == 1)
        #expect(history.usage.adapter == 300 - shift)
    }
    let span = DateInterval(start: origin, duration: 3600)
    var ended = BatteryHistory(interval: span, healthInterval: span)
    ended.add(ChargeRecord(time: origin.addingTimeInterval(-300), level: 80, source: .charging))
    ended.add(ChargeRecord(time: origin, level: 80, source: .adapter))
    #expect(ended.usage.sessions == 0)
}

@Test func historyReductionKeepsShortBatteryRunsAndLimitChanges() {
    for count in [840, 841, 1001] {
        let span = DateInterval(start: origin, duration: Double(count) * 300)
        var h = BatteryHistory(interval: span, healthInterval: span)
        for i in 0..<count {
            let onBattery = (2...3).contains(i)
            h.add(
                ChargeRecord(
                    time: origin.addingTimeInterval(Double(i) * 300), level: 80,
                    source: onBattery ? .battery : .adapter, milliwatts: 0, systemMW: 8100, limit: onBattery ? nil : 80)
            )
        }
        h.flush()
        let chart = StatisticsChartData(charge: h)
        #expect(h.usage.battery == 600)
        #expect(h.points.count <= 840)
        #expect(h.points.contains { $0.source == .battery })
        #expect(chart.limits.count == 2)
        #expect(chart.limits.first?.end == origin.addingTimeInterval(600))
        #expect(chart.limits.last?.start == origin.addingTimeInterval(1200))
    }
}

@Test func historyDenseTransitionsDoNotInventContinuousLimits() {
    let span = DateInterval(start: origin, duration: 21_000)
    var h = BatteryHistory(interval: span, healthInterval: span)
    for i in 0..<21_000 {
        let battery = i.isMultiple(of: 2)
        h.add(
            ChargeRecord(
                time: origin.addingTimeInterval(Double(i)), level: 80,
                source: battery ? .battery : .adapter, milliwatts: 0, systemMW: 10_000, limit: battery ? nil : 80))
    }
    h.flush()
    let chart = StatisticsChartData(charge: h)
    #expect(h.points.count <= 840)
    #expect(h.points.contains { $0.skipsSourceChange })
    #expect(chart.limits.allSatisfy { $0.end.timeIntervalSince($0.start) <= 1 })
    #expect(h.points.allSatisfy { !$0.startsSystemSegment })
    #expect(h.usage.battery == 10_500)
}

@Test func historyCompletesPartialHealthWithoutOverwritingKnownFields() async throws {
    let store = BatteryHistoryStore()
    let first = Calendar.current.startOfDay(for: origin).addingTimeInterval(3600)
    try await store.save(HealthRecord(time: first, report: HealthReport(capacity: nil, cycles: 88)))
    try await store.save(
        HealthRecord(
            time: first.addingTimeInterval(60),
            report: HealthReport(capacity: 91, cycles: 89, condition: .normal)))
    let h = try await store.history(HistoryQuery(), now: first.addingTimeInterval(120))
    #expect(h.health.count == 1)
    #expect(h.health.first?.time == first)
    #expect(h.health.first?.report == HealthReport(capacity: 91, cycles: 88, condition: .normal))
}

@MainActor @Test func historyClearIgnoresEarlierInFlightReport() async throws {
    let store = BatteryHistoryStore()
    let stats = StatisticsViewModel(store: store)
    let gate = DispatchSemaphore(value: 0)
    let health = BatteryHealth {
        gate.wait()
        return HealthReport(capacity: 90)
    }
    stats.start(health: health)
    await stats.waitForRefresh()
    health.refresh()
    stats.clear()
    await stats.waitForRefresh()
    gate.signal()
    await health.waitForRefresh()
    await stats.waitForRefresh()
    #expect(health.maximumCapacity == 90)
    #expect(try await store.lastHealthDate() == nil)
}

@MainActor @Test func historyRetriesFailedWritesSeparatelyFromConfirmedDeletion() async throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appending(path: "history.sqlite")
    let store = BatteryHistoryStore(file: file)
    let stats = StatisticsViewModel(store: store)
    let health = BatteryHealth { nil }
    stats.start(health: health)
    stats.setVisible(true)
    await stats.waitForRefresh()
    let writer = try #require(stats.recorder)
    try databaseFixture(
        file, sql: "CREATE TRIGGER blocked BEFORE INSERT ON charge BEGIN SELECT RAISE(FAIL,'blocked'); END")
    let now = Date().addingTimeInterval(-600)
    stats.observe(ChargeRecord(time: now, level: 60, source: .battery))
    await stats.waitForRefresh()
    #expect(writer.writeFailed)
    try databaseFixture(file, sql: "DROP TRIGGER blocked")
    writer.retryWrites()
    await stats.waitForRefresh()
    #expect(!writer.writeFailed)
    #expect(stats.history?.points.count == 1)
    stats.setRecording(false)
    try databaseFixture(
        file, sql: "CREATE TRIGGER blocked BEFORE DELETE ON charge BEGIN SELECT RAISE(FAIL,'blocked'); END")
    stats.clear()
    await stats.waitForRefresh()
    #expect(writer.clearFailed)
    try databaseFixture(file, sql: "DROP TRIGGER blocked")
    stats.retryRead()
    await stats.waitForRefresh()
    #expect(writer.clearFailed && stats.history?.points.count == 1)
    stats.clear()
    await stats.waitForRefresh()
    #expect(!writer.clearFailed && stats.history?.points.isEmpty == true)
}

@MainActor @Test func historyFailedQueryNeverShowsPreviousPeriod() async throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appending(path: "history.sqlite")
    let store = BatteryHistoryStore(file: file)
    let stats = StatisticsViewModel(store: store)
    stats.setVisible(true)
    await stats.waitForRefresh()
    #expect(stats.history?.interval.duration == 86_400)
    try databaseFixture(file, sql: "ALTER TABLE charge RENAME TO inaccessible")
    stats.query.period = .week
    #expect(stats.history == nil)
    await stats.waitForRefresh()
    #expect(stats.readFailed && !stats.loading && stats.history == nil)
    try databaseFixture(file, sql: "ALTER TABLE inaccessible RENAME TO charge")
    stats.retryRead()
    await stats.waitForRefresh()
    #expect(!stats.readFailed && stats.history != nil)
    #expect((stats.history?.interval.duration ?? 0) > 6 * 86_400)
}

@MainActor @Test func historyUsesConfirmedTargetDuringHoldAndDraftEdits() async throws {
    let suite = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(
        ["percent": 80, "upper": 80, "lower": 78, "active": 0, "holdAt": 85], forKey: "sessionChargeLimit")
    let hardware = TestHardware()
    hardware.level = 85
    hardware.values[.upper] = 85
    let store = BatteryHistoryStore()
    let stats = StatisticsViewModel(store: store)
    let model = ChargeViewModel(
        preferences: PreferencesViewModel(defaults: defaults), power: .simulated(hardware),
        updates: UpdateViewModel(defaults: defaults), statistics: stats)
    stats.start(health: model.readings.health)
    await stats.waitForRefresh()
    model.refresh()
    model.choose(65)
    stats.interrupt()
    model.refresh()
    await model.readings.health.waitForRefresh()
    await stats.waitForRefresh()
    let snapshot = try await store.history(HistoryQuery(), now: Date().addingTimeInterval(1))
    #expect(model.panel.selected == 65 && model.panel.limit == 80)
    #expect(snapshot.points.map(\.limit) == [80, 80])
    #expect(snapshot.points.map(\.level) == [85, 85])
    #expect(hardware.writes.isEmpty)
}

@MainActor @Test func historyNextSampleRecoversFailedBatchWithoutASecondPollLoop() async throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appending(path: "history.sqlite")
    let store = BatteryHistoryStore(file: file)
    _ = try await store.lastHealthDate()
    let writer = HistoryRecorder(store: store)
    try databaseFixture(
        file, sql: "CREATE TRIGGER blocked BEFORE INSERT ON charge BEGIN SELECT RAISE(FAIL,'blocked'); END")
    writer.record(ChargeRecord(time: origin, level: 50, source: .battery))
    writer.record(HealthRecord(time: origin, report: HealthReport(capacity: 90)))
    await writer.waitForWrites()
    #expect(writer.writeFailed)
    try databaseFixture(file, sql: "DROP TRIGGER blocked")
    writer.record(ChargeRecord(time: origin.addingTimeInterval(60), level: 49, source: .battery))
    await writer.waitForWrites()
    let restored = try await store.history(HistoryQuery(), now: origin.addingTimeInterval(120))
    #expect(!writer.writeFailed)
    #expect(restored.points.map(\.level) == [50, 49])
    #expect(restored.health.first?.report.capacity == 90)
    #expect(restored.usage.battery == 60)
}

@Test func historyPrefersACompleteBatterySectionToPartialCycles() throws {
    let input = try JSONSerialization.data(withJSONObject: [
        "SPPowerDataType": [
            ["sppower_battery_health_info": ["sppower_battery_cycle_count": 123]],
            [
                "sppower_battery_health_info": [
                    "sppower_battery_health_maximum_capacity": 93,
                    "sppower_battery_cycle_count": 125,
                ]
            ],
        ]
    ])
    #expect(HealthReport.parse(input) == HealthReport(capacity: 93, cycles: 125))
}
