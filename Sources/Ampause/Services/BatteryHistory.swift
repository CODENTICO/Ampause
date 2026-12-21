import Foundation

enum HistoryPeriod: CaseIterable, Sendable {
    case day, week, month, all, custom

    func interval(now: Date, first: Date?, days: HistoryDays, calendar: Calendar) -> DateInterval {
        let start: Date
        switch self {
        case .day: start = now.addingTimeInterval(-86_400)
        case .week, .month:
            start = calendar.date(byAdding: .day, value: self == .week ? -7 : -30, to: now) ?? now
        case .all: start = min(first ?? now, now.addingTimeInterval(-3600))
        case .custom:
            // Calendar arithmetic keeps a selected day intact across daylight saving changes.
            let end = calendar.dateInterval(of: .day, for: days.last)?.end ?? days.last
            return DateInterval(start: calendar.startOfDay(for: days.first), end: end)
        }
        return DateInterval(start: start, end: now)
    }
}

enum HealthPeriod: CaseIterable, Sendable {
    case selected, month, halfYear, year, all

    func interval(selected: DateInterval, now: Date, first: Date?, calendar: Calendar) -> DateInterval {
        if self == .selected { return selected }
        let months = self == .month ? 1 : (self == .halfYear ? 6 : 12)
        let start =
            self == .all
            ? min(first ?? now, now.addingTimeInterval(-86_400))
            : calendar.date(byAdding: .month, value: -months, to: now) ?? selected.start
        return DateInterval(start: start, end: now)
    }
}

/// Both endpoints are included, even when only one day is selected.
struct HistoryDays: Equatable, Sendable {
    let first: Date
    let last: Date

    init(_ date: Date = Date(), through end: Date? = nil, calendar: Calendar = .current) {
        first = calendar.startOfDay(for: min(date, end ?? date))
        last = calendar.startOfDay(for: max(date, end ?? date))
    }

    func starting(on day: Date) -> Self {
        Self(day, through: max(day, last))
    }

    func ending(on day: Date) -> Self {
        Self(min(first, day), through: day)
    }

    func shifted(forward: Bool, now: Date = Date(), calendar: Calendar = .current) -> Self {
        let span = calendar.dateComponents([.day], from: first, to: last).day ?? 0
        let offset = forward ? span + 1 : -(span + 1)
        guard let next = calendar.date(byAdding: .day, value: offset, to: last) else { return self }
        let end = min(next, calendar.startOfDay(for: now))
        guard let start = calendar.date(byAdding: .day, value: -span, to: end) else { return self }
        return Self(start, through: end, calendar: calendar)
    }
}

struct HistoryQuery: Equatable, Sendable {
    var period = HistoryPeriod.day
    var days = HistoryDays()
    var healthPeriod = HealthPeriod.month
}

struct ChargeRecord: Sendable, Equatable {
    // These values are persisted. Value 4 was used for imported readings.
    enum Source: Int, CaseIterable, Sendable {
        case battery = 0
        case adapter = 1
        case charging = 2
        case drain = 3
    }

    let time: Date
    let level: Int
    let source: Source
    let milliwatts: Int?
    let systemMW: Int?
    let limit: Int?
    let startsSegment: Bool

    init(
        time: Date, level: Int, source: Source, milliwatts: Int? = nil, systemMW: Int? = nil, limit: Int? = nil,
        startsSegment: Bool = false
    ) {
        self.time = time
        self.level = level
        self.source = source
        self.milliwatts = milliwatts
        self.systemMW = systemMW
        self.limit = limit
        self.startsSegment = startsSegment
    }

    func startingSegment() -> Self {
        Self(
            time: time, level: level, source: source, milliwatts: milliwatts, systemMW: systemMW, limit: limit,
            startsSegment: true)
    }

    func needsRecording(after last: Self) -> Bool {
        startsSegment || time < last.time || time.timeIntervalSince(last.time) >= 300
            || source != last.source || limit != last.limit || atLimit != last.atLimit
            || (level > 80) != (last.level > 80)
            || (milliwatts == nil) != (last.milliwatts == nil)
            || (systemMW == nil) != (last.systemMW == nil)
    }

    var atLimit: Bool { source == .adapter && level == limit }
    static let maxGap: TimeInterval = 7 * 60

    func continues(_ previous: Self) -> Bool {
        !startsSegment && time >= previous.time && time.timeIntervalSince(previous.time) <= Self.maxGap
    }
}

struct HealthRecord: Sendable {
    let time: Date
    let report: HealthReport
}

struct BatteryUsage: Sendable {
    var battery: TimeInterval = 0
    var adapter: TimeInterval = 0
    var atLimit: TimeInterval = 0
    var above80: TimeInterval = 0
    var sessions = 0
    private var measured: TimeInterval = 0
    private var energy: Double = 0
    var averageWatts: Double? { measured > 0 ? energy / measured / 1000 : nil }

    mutating func add(_ point: ChargeRecord, after previous: ChargeRecord?, in interval: DateInterval) {
        let continuous = previous.map(point.continues) == true
        // An ongoing session can have a reading exactly at the left edge.
        // Its preceding interval contributes zero seconds, so count it here.
        let firstAtStart = point.time == interval.start && previous?.time != point.time
        if point.time >= interval.start, point.time < interval.end, point.source == .charging,
            !continuous || previous?.source != .charging || firstAtStart
        {
            sessions += 1
        }
        guard continuous, let previous else { return }
        let start = max(interval.start, previous.time)
        let end = min(interval.end, point.time)
        let seconds = end.timeIntervalSince(start)
        guard seconds > 0 else { return }
        if previous.source == .battery { battery += seconds } else { adapter += seconds }
        if previous.atLimit { atLimit += seconds }
        if previous.level > 80 { above80 += seconds }
        guard previous.source == .charging else { return }
        if previous.time < interval.start { sessions += 1 }
        if let power = previous.milliwatts, power > 0 {
            energy += Double(power) * seconds
            measured += seconds
        }
    }
}

struct BatteryHistory: Sendable {
    let interval: DateInterval
    let healthInterval: DateInterval
    var health: [HealthRecord] = []
    private(set) var usage = BatteryUsage()
    private var previous: ChargeRecord?
    private var series = HistorySeries()
    var points: [HistoryPoint] { series.points }

    init(interval: DateInterval, healthInterval: DateInterval) {
        self.interval = interval
        self.healthInterval = healthInterval
    }

    mutating func add(_ point: ChargeRecord) {
        usage.add(point, after: previous, in: interval)
        defer { previous = point }
        guard point.time >= interval.start, point.time < interval.end else { return }
        let interrupted = previous.map { !point.continues($0) } ?? point.startsSegment
        series.add(HistoryPoint(point, interrupted: interrupted), in: interval)
    }

    mutating func flush() { series.flush() }
}
