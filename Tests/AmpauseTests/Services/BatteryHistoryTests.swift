import Foundation
import SQLite3
import Testing

@testable import Ampause
@testable import PowerKit

@Test func batteryHistoryOpensOldDatabaseWithoutInventingMacPower() async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    var db: OpaquePointer?
    try #require(sqlite3_open(file.path, &db) == SQLITE_OK)
    let setup = """
        CREATE TABLE charge(time INTEGER PRIMARY KEY, level INTEGER NOT NULL, source INTEGER NOT NULL,
            power INTEGER, ceiling INTEGER, interrupted INTEGER NOT NULL);
        INSERT INTO charge VALUES(1800000000,73,2,25000,80,1);
        PRAGMA user_version=1;
        """
    let result = sqlite3_exec(db, setup, nil, nil, nil)
    sqlite3_close(db)
    try #require(result == SQLITE_OK)
    let store = BatteryHistoryStore(file: file)
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    try await store.save(
        ChargeRecord(
            time: start.addingTimeInterval(300), level: 76, source: .charging,
            milliwatts: 23_000, systemMW: 13_450, limit: 80))
    let reopened = BatteryHistoryStore(file: file)
    let points = try await reopened.history(HistoryQuery(), now: start.addingTimeInterval(330)).points
    #expect(points.map(\.watts) == [25, 23])
    #expect(points.map(\.systemWatts) == [nil, 13.45])
    #expect(points.map(\.limit) == [80, 80])
}

@Test func batteryPowerKeepsSystemLoadSeparateFromChargingAndACInput() {
    let now = Date()
    let battery = Battery(percent: 42, onAC: true, charging: true)
    var monitor = ChargeMonitor()
    let sample = PowerReading(updated: now, load: nil, batteryMW: 100_000, adapterMW: 119_000, systemMW: 18_190)
    monitor.update(battery, settings: nil, reading: sample, now: now)
    #expect(monitor.systemMW == 18_190 && monitor.batteryMW == 100_000)
    monitor.update(battery, settings: nil, reading: sample, now: now.addingTimeInterval(180))
    #expect(monitor.systemMW == nil && monitor.batteryMW == nil)
    let unknown = PowerReading(updated: now, load: nil, batteryMW: 0, adapterMW: 20_000)
    monitor.update(battery, settings: nil, reading: unknown, now: now)
    #expect(monitor.systemMW == nil)
}

@Test func batteryHistoryKeepsLocalReadingsAndIgnoresLegacyLogEntries() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("records.sqlite")
    let store = BatteryHistoryStore(file: file)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let first = now.addingTimeInterval(-7200)
    let last = first.addingTimeInterval(300)
    try await store.save(ChargeRecord(time: first, level: 80, source: .battery))
    try await store.save(ChargeRecord(time: last, level: 79, source: .battery))
    try await store.save(
        HealthRecord(time: last, report: HealthReport(capacity: 92, cycles: 112, condition: .normal)))

    // Simulate the old build, with a much older log entry and one between two local samples.
    var db: OpaquePointer?
    try #require(sqlite3_open(file.path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    let insert = """
        PRAGMA user_version=1;
        INSERT INTO charge(time,level,source,interrupted) VALUES (1799800000,23,4,1),(1799992900,41,4,1);
        """
    try #require(sqlite3_exec(db, insert, nil, nil, nil) == SQLITE_OK)
    let reopened = BatteryHistoryStore(file: file)
    #expect(try await reopened.lastHealthDate() == last)
    let query = HistoryQuery(period: .all)
    let result = try await reopened.history(query, now: now)
    #expect(result.interval.start == first)
    #expect(result.points.map(\.level) == [80, 79])
    #expect(result.usage.battery == 300)
    #expect(result.health.first?.report == HealthReport(capacity: 92, cycles: 112, condition: .normal))
    let older = try await reopened.history(
        HistoryQuery(period: .custom, days: HistoryDays(Date(timeIntervalSince1970: 1_799_800_000))), now: now)
    #expect(older.points.isEmpty)
    try await reopened.clear()
    let empty = try await store.history(query, now: now)
    #expect(empty.points.isEmpty && empty.health.isEmpty)
    #expect(try await store.lastHealthDate() == nil)
}

@Test func batteryHistorySupportsOldCalendarDaysAndDST() async throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let start = try #require(calendar.date(from: DateComponents(year: 2015, month: 3, day: 8)))
    let end = try #require(calendar.date(byAdding: .day, value: 1, to: start))
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let store = BatteryHistoryStore()
    let dates = [
        start.addingTimeInterval(-100), start, start.addingTimeInterval(200), end.addingTimeInterval(-80), end,
    ]
    for (index, time) in dates.enumerated() {
        try await store.save(ChargeRecord(time: time, level: 78 + index, source: .battery))
    }
    try await store.save(HealthRecord(time: start, report: HealthReport(capacity: 98)))
    let days = HistoryDays(start.addingTimeInterval(1234), through: start.addingTimeInterval(5678), calendar: calendar)
    let day = HistoryQuery(period: .custom, days: days, healthPeriod: .selected)
    #expect(days.first == start && days.last == start)
    let selected = try await store.history(day, now: now, calendar: calendar)
    #expect(selected.interval.duration == 23 * 3600)
    #expect(selected.points.map(\.level) == [79, 80, 81])
    #expect(selected.health.first?.report.capacity == 98)
    #expect(selected.usage.battery == 280 && selected.usage.above80 == 80)
    var range = day
    range.days = HistoryDays(end, through: start, calendar: calendar)
    let extended = try await store.history(range, now: now, calendar: calendar)
    #expect(extended.points.last?.level == 82)
    #expect(extended.interval.duration == 47 * 3600)
    let all = try await store.history(HistoryQuery(period: .all), now: now, calendar: calendar)
    #expect(all.interval.start < start)
    #expect(all.usage.battery == 380)
}

@Test func editingPeriodBoundsKeepsTheOtherDateWhenPossible() throws {
    let calendar = Calendar(identifier: .gregorian)
    let first = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 15)))
    let middle = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 18)))
    let last = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 22)))
    let days = HistoryDays(first, through: last)
    #expect(days.starting(on: middle) == HistoryDays(middle, through: last))
    #expect(days.ending(on: middle) == HistoryDays(first, through: middle))
    #expect(HistoryDays(middle).starting(on: last) == HistoryDays(last))
    #expect(HistoryDays(middle).ending(on: first) == HistoryDays(first))
    #expect(days.ending(on: first.addingTimeInterval(3600)) == HistoryDays(first))
    #expect(!days.title(for: first, now: middle).contains("2026"))
}

@Test func selectedDaysShiftAcrossDSTAndStopAtToday() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    func date(_ month: Int, _ day: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
    }
    let today = try date(11, 3)
    let current = try HistoryDays(date(11, 2), through: today, calendar: calendar)
    let previous = current.shifted(forward: false, now: today, calendar: calendar)
    #expect(previous.first == (try date(10, 31)))
    #expect(previous.last == (try date(11, 1)))
    #expect(previous.shifted(forward: true, now: today, calendar: calendar) == current)
    #expect(current.shifted(forward: true, now: today, calendar: calendar) == current)
    let recent = try HistoryDays(date(11, 1), through: date(11, 2), calendar: calendar)
    #expect(recent.shifted(forward: true, now: today, calendar: calendar) == current)
    let single = try HistoryDays(date(11, 1), calendar: calendar)
    let tomorrow = single.shifted(forward: true, now: today, calendar: calendar)
    #expect(tomorrow.first == (try date(11, 2)))
    #expect(tomorrow.first == tomorrow.last)
}

@Test func batteryUsageExcludesSleepAndRecordingGaps() {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let span = DateInterval(start: start, duration: 7200)
    var history = BatteryHistory(interval: span, healthInterval: span)
    func add(_ offset: Double, _ level: Int, _ source: ChargeRecord.Source, _ power: Int? = nil, wake: Bool = false) {
        history.add(
            ChargeRecord(
                time: start.addingTimeInterval(offset), level: level, source: source,
                milliwatts: power, limit: 80, startsSegment: wake))
    }
    add(240, 70, .charging, 20_000)
    add(540, 78, .charging, 10_000)
    add(640, 80, .adapter)
    add(900, 80, .battery)
    add(1020, 75, .battery, wake: true)
    add(1320, 70, .battery)
    add(3600, 90, .drain, -3000)
    add(3900, 89, .adapter)
    history.flush()
    #expect(history.usage.battery == 300)
    #expect(history.usage.adapter == 960)
    #expect(history.usage.atLimit == 260)
    #expect(history.usage.above80 == 300)
    #expect(history.usage.sessions == 1)
    #expect(history.usage.averageWatts == 17.5)
    #expect(history.points.first(where: { $0.level == 90 })?.startsSegment == true)
}

@Test func batteryPowerAxisFitsSignedReadingsAndGaps() throws {
    func scale(_ powers: [Int?]) -> BatteryPowerScale? {
        BatteryPowerScale(readings: powers.compactMap { $0 }.map { Double($0) / 1000 })
    }
    #expect(scale([nil, nil]) == nil)
    #expect(scale([0, nil])?.ticks == [-1, 0, 1])
    for (low, high, lower, upper) in [(-12, 25, -15, 30), (-18, 65, -20, 80), (-25, 100, -30, 120), (-15, 0, -20, 0)] {
        let axis = try #require(scale([low * 1000, nil, high * 1000]))
        #expect(axis.ticks.first == Double(lower))
        #expect(axis.ticks.last == Double(upper))
    }
    for mw in [1, 55, 330, 750, 1234, 5600, 140000, 240000, 300000] {
        for values in [[mw], [-mw], [-mw, mw], [-100, mw]] {
            let ticks = try #require(scale(values.map { Optional($0) })?.ticks)
            #expect(ticks.contains(0) && ticks.count <= 6)
            #expect(ticks == ticks.sorted())
            let start = try #require(ticks.first)
            let end = try #require(ticks.last)
            #expect(values.allSatisfy { (start...end).contains(Double($0) / 1000) })
        }
    }
}

@Test func batteryPlotBoundsWorkWithoutLosingUsageOrPeaks() {
    let start = Date(timeIntervalSince1970: 1_600_000_000)
    let span = DateInterval(start: start, duration: 365 * 86_400)
    var history = BatteryHistory(interval: span, healthInterval: span)
    for i in 0..<105_120 {
        let level = i == 19 ? 100 : (i == 31 ? 10 : 80)
        let mw = i == 8 ? 140_000 : (i == 14 ? -32_000 : 0)
        history.add(
            ChargeRecord(
                time: start.addingTimeInterval(Double(i) * 300), level: level, source: .adapter,
                milliwatts: i == 3200 ? nil : mw, systemMW: i == 52 ? 89_000 : (i == 39 ? 3000 : 8000)))
    }
    history.flush()
    #expect(history.points.count <= 840)
    #expect(history.points.compactMap(\.watts).max() == 140)
    #expect(history.points.compactMap(\.watts).min() == -32)
    #expect(history.points.compactMap(\.systemWatts).min() == 3)
    #expect(history.points.compactMap(\.systemWatts).max() == 89)
    #expect(history.points.allSatisfy { !$0.startsSystemSegment })
    #expect(history.points.contains { $0.startsPowerSegment })
    #expect(history.points.allSatisfy { !$0.startsSegment })
    #expect(Set(history.points.map(\.time)).count == history.points.count)
    #expect(history.points.map(\.level).min() == 10 && history.points.map(\.level).max() == 100)
    #expect(history.usage.adapter == span.duration - 300)
}

@MainActor @Test func batteryRecorderThrottlesPollsAndHonorsPausing() async throws {
    let name = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = BatteryHistoryStore()
    let recorder = StatisticsViewModel(store: store, defaults: defaults)
    let health = BatteryHealth { nil }
    recorder.start(health: health)
    await recorder.waitForRefresh()
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func record(_ seconds: Int, _ source: ChargeRecord.Source, _ power: Int?) {
        recorder.observe(
            ChargeRecord(
                time: start.addingTimeInterval(Double(seconds)), level: 80, source: source, milliwatts: power, limit: 80
            ))
    }
    for i in 0...900 { record(i, .adapter, 0) }
    record(910, .drain, -5000)
    recorder.setRecording(false)
    let restored = StatisticsViewModel(store: store, defaults: defaults)
    #expect(!restored.recording)
    record(930, .adapter, 0)
    recorder.setRecording(true)
    record(960, .adapter, nil)
    recorder.accept(HealthReport(capacity: 90), now: start)
    recorder.accept(HealthReport(capacity: 91), now: start.addingTimeInterval(5))
    await recorder.waitForRefresh()
    let result = try await store.history(HistoryQuery(period: .day), now: start.addingTimeInterval(1000))
    #expect(result.points.count == 6)
    #expect(result.points.first?.watts == 0)
    #expect(result.points.last?.watts == nil)
    #expect(result.points[4].reading.milliwatts == -5000)
    #expect(result.points.last?.startsSegment == true)
    #expect(result.health.count == 1)
    #expect(result.usage.adapter == 910)
    #expect(recorder.history == nil)
    recorder.setVisible(true)
    recorder.clear()
    await recorder.waitForRefresh()
    #expect(recorder.history?.points.isEmpty == true)
    recorder.setVisible(false)
    #expect(recorder.history == nil)
}

@MainActor @Test func batteryHistorySharesLivePollAndDailyHealthReport() async throws {
    let suite = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = BatteryHistoryStore()
    let hw = TestHardware()
    hw.online = false
    var client = PowerClient.simulated(hw)
    client.inputs.telemetry = {
        PowerReading(updated: Date(), load: nil, batteryMW: -3456, adapterMW: nil, systemMW: 3310)
    }
    client.health = { HealthReport(capacity: 96, cycles: 45, condition: .normal) }
    let statistics = StatisticsViewModel(store: store, defaults: defaults)
    let model = ChargeViewModel(
        preferences: PreferencesViewModel(defaults: defaults), power: client,
        updates: UpdateViewModel(defaults: defaults), statistics: statistics)
    statistics.start(health: model.readings.health)
    await statistics.waitForRefresh()
    model.refresh()
    await model.readings.health.waitForRefresh()
    await statistics.waitForRefresh()
    #expect(statistics.history == nil)
    statistics.setVisible(true)
    await statistics.waitForRefresh()
    let result = try #require(statistics.history)
    #expect(result.points.first?.reading.milliwatts == -3456)
    #expect(result.points.first?.reading.systemMW == 3310)
    #expect(result.health.first?.report.cycles == 45)
    #expect(model.readings.health.cycleCount == 45)
    #expect(result.health.first?.report.capacity == model.readings.health.maximumCapacity)
    statistics.setVisible(false)
    let next = StatisticsViewModel(store: store, defaults: defaults)
    let second = ChargeViewModel(
        preferences: PreferencesViewModel(defaults: defaults), power: client,
        updates: UpdateViewModel(defaults: defaults), statistics: next)
    next.start(health: second.readings.health)
    await next.waitForRefresh()
    second.refresh()
    await second.readings.health.waitForRefresh()
    #expect(second.readings.health.maximumCapacity == nil)
    model.readings.health.invalidate()
    #expect(model.readings.health.cycleCount == nil)
    #expect(hw.writes.isEmpty)
}
