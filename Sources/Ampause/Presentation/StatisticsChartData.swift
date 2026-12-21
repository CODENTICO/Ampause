import SwiftUI

extension ChargeRecord.Source {
    var color: Color {
        switch self {
        case .battery: .blue
        case .charging: .green
        case .adapter: .secondary
        case .drain: .orange
        }
    }
}

struct StatisticsChartData {
    enum Metric {
        case level, consumption, flow, capacity

        var title: String {
            switch self {
            case .level: localized("Charge Level")
            case .consumption: localized("Mac Power Usage")
            case .flow: localized("Charging and Discharging")
            case .capacity: localized("Maximum Capacity")
            }
        }

        var watts: Bool { self == .consumption || self == .flow }

        func value(_ point: HistoryPoint) -> Double? {
            switch self {
            case .level, .capacity: Double(point.level)
            case .flow: point.watts
            case .consumption: point.systemWatts
            }
        }

        func color(_ source: ChargeRecord.Source) -> Color {
            self == .consumption ? .indigo : source.color
        }

        func connects(_ a: HistoryPoint, _ b: HistoryPoint) -> Bool {
            if self == .capacity { return b.time.timeIntervalSince(a.time) <= 2 * 86_400 }
            if b.startsSegment || (self != .consumption && b.skipsSourceChange) { return false }
            switch self {
            case .flow: return !b.startsPowerSegment && a.watts != nil && b.watts != nil
            case .consumption: return !b.startsSystemSegment && a.systemWatts != nil && b.systemWatts != nil
            default: return true
            }
        }
    }

    struct Plot {
        let metric: Metric
        let vertices: [Vertex]
        let ticks: [Double]
    }

    struct Vertex: Identifiable {
        let id: Int
        let time: Date
        let value: Double
        let series: Int
        let source: ChargeRecord.Source
        let isolated: Bool
    }

    struct LimitSpan: Identifiable {
        var id: Date { start }
        let start: Date
        var end: Date
        let level: Int
    }

    let interval: DateInterval
    let points: [HistoryPoint]
    let plots: [Plot]
    let limits: [LimitSpan]

    init(charge: BatteryHistory) {
        self.init(interval: charge.interval, points: charge.points, health: false)
    }

    init(health: BatteryHistory) {
        let samples = health.health.compactMap { record in
            record.report.capacity.map { HistoryPoint(ChargeRecord(time: record.time, level: $0, source: .battery)) }
        }
        self.init(interval: health.healthInterval, points: samples, health: true)
    }

    private init(interval: DateInterval, points: [HistoryPoint], health: Bool) {
        self.interval = interval
        self.points = points
        let metrics: [Metric] = health ? [.capacity] : [.level, .consumption, .flow]
        plots = metrics.map { metric in
            let ticks: [Double]
            switch metric {
            case .level, .capacity:
                if metric == .capacity, let minimum = points.map(\.level).min() {
                    let lower = max(0, (minimum - 1) / 5 * 5)
                    ticks = stride(from: lower, through: 100, by: max(1, (100 - lower) / 5)).map(Double.init)
                } else {
                    ticks = [0, 25, 50, 75, 100]
                }
            case .flow, .consumption:
                let scale = BatteryPowerScale(readings: points.compactMap(metric.value))
                ticks = scale?.ticks ?? (metric == .flow ? [-40, -20, 0, 20, 40] : [0, 10, 20, 30, 40])
            }
            return Plot(metric: metric, vertices: Self.vertices(points, metric: metric), ticks: ticks)
        }
        var spans: [LimitSpan] = []
        for (previous, point) in zip(points, points.dropFirst()) {
            guard !point.startsSegment, !point.skipsLimitChange, point.time > previous.time, let limit = previous.limit
            else { continue }
            if spans.last?.end == previous.time && spans.last?.level == limit {
                spans[spans.count - 1].end = point.time
            } else {
                spans.append(LimitSpan(start: previous.time, end: point.time, level: limit))
            }
        }
        limits = spans
    }

    private static func vertices(_ points: [HistoryPoint], metric: Metric) -> [Vertex] {
        var lines: [Vertex] = []
        var series = 0
        func append(_ time: Date, _ value: Double, _ source: ChargeRecord.Source, isolated: Bool = false) {
            lines.append(
                Vertex(id: lines.count, time: time, value: value, series: series, source: source, isolated: isolated))
        }

        for (index, point) in points.enumerated() {
            guard let value = metric.value(point) else { continue }
            let joined = index > 0 && metric.connects(points[index - 1], point)
            let end = index + 1 == points.count || !metric.connects(point, points[index + 1])
            if joined {
                let previous = points[index - 1]
                if metric != .consumption, previous.source != point.source {
                    // When power changes sign, switch colors where the line crosses zero.
                    if metric == .flow, let before = previous.watts, before != value, before * value <= 0 {
                        let time = previous.time.addingTimeInterval(
                            point.time.timeIntervalSince(previous.time) * before / (before - value))
                        if before != 0 { append(time, 0, previous.source) }
                        series += 1
                        if value != 0 { append(time, 0, point.source) }
                    } else {
                        append(point.time, value, previous.source)
                        series += 1
                    }
                }
            } else {
                series += 1
            }
            append(point.time, value, point.source, isolated: !joined && end)
        }
        return lines
    }
}
