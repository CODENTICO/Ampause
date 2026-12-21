import Foundation

/// Continuity belongs to this selection, never to the stored reading.
struct HistoryPoint: Sendable {
    let reading: ChargeRecord
    let startsSegment: Bool
    let startsPowerSegment: Bool
    let startsSystemSegment: Bool
    let skipsSourceChange: Bool
    let skipsLimitChange: Bool

    init(
        _ reading: ChargeRecord, interrupted: Bool = false, powerGap: Bool = false, systemGap: Bool = false,
        skippedSource: Bool = false, skippedLimit: Bool = false
    ) {
        self.reading = reading
        startsSegment = interrupted
        startsPowerSegment = powerGap
        startsSystemSegment = systemGap
        skipsSourceChange = skippedSource
        skipsLimitChange = skippedLimit
    }

    var time: Date { reading.time }
    var level: Int { reading.level }
    var source: ChargeRecord.Source { reading.source }
    var limit: Int? { reading.limit }
    var watts: Double? { reading.milliwatts.map { Double($0) / 1000 } }
    var systemWatts: Double? { reading.systemMW.map { Double($0) / 1000 } }
}

/// Stream long selections in bounded space. Each bin gets ten slots for its
/// endpoints, the three pairs of extrema and changes of source or limit.
struct HistorySeries: Sendable {
    private static let bins = 84
    private static let slots = 10
    private(set) var points: [HistoryPoint] = []
    private var bin = -1
    private var sequence = 0
    private var plotted = 0
    private var latest: Sample?
    private var boundaries: [Sample] = []
    private var first: Sample?
    private var low: Sample?
    private var high: Sample?
    private var lowPower: Sample?
    private var highPower: Sample?
    private var lowLoad: Sample?
    private var highLoad: Sample?

    // Even when a bin is too dense to draw every transition, never connect
    // samples across an omitted change. The two meters can go missing independently.
    private struct Breaks {
        var interruption = 0
        var power = 0
        var system = 0
        var source = 0
        var limit = 0
    }
    private var breaks = Breaks()

    private struct Sample {
        let index: Int
        let reading: ChargeRecord
        let breaks: Breaks
    }

    mutating func add(_ point: HistoryPoint, in interval: DateInterval) {
        if bin == -1 {
            points.append(point)
            guard points.count > Self.bins * Self.slots else { return }
            let original = points
            points = []
            for item in original { reduce(item, in: interval) }
        } else {
            reduce(point, in: interval)
        }
    }

    private mutating func reduce(_ point: HistoryPoint, in interval: DateInterval) {
        let offset = point.time.timeIntervalSince(interval.start) / max(1, interval.duration)
        let index = min(Self.bins - 1, Int(offset * Double(Self.bins)))
        if index != bin {
            flush()
            bin = index
        }
        let reading = point.reading
        sequence += 1
        if point.startsSegment { breaks.interruption = sequence }
        if reading.milliwatts == nil { breaks.power = sequence }
        if reading.systemMW == nil { breaks.system = sequence }
        let sample = Sample(index: sequence, reading: reading, breaks: breaks)
        if let previous = latest?.reading {
            if reading.source != previous.source { breaks.source = sequence }
            if reading.limit != previous.limit { breaks.limit = sequence }
            if breaks.source == sequence || breaks.limit == sequence {
                if boundaries.count == Self.slots { boundaries.removeLast() }
                boundaries.append(sample)
            }
        }
        latest = sample
        if first == nil { first = sample }
        if point.level < (low?.reading.level ?? Int.max) { low = sample }
        if point.level >= (high?.reading.level ?? Int.min) { high = sample }
        if let power = reading.milliwatts {
            if power < (lowPower?.reading.milliwatts ?? Int.max) { lowPower = sample }
            if power >= (highPower?.reading.milliwatts ?? Int.min) { highPower = sample }
        }
        if let load = reading.systemMW {
            if load < (lowLoad?.reading.systemMW ?? Int.max) { lowLoad = sample }
            if load >= (highLoad?.reading.systemMW ?? Int.min) { highLoad = sample }
        }
    }

    mutating func flush() {
        guard first != nil else { return }
        let extrema = [first, latest, low, high, lowPower, highPower, lowLoad, highLoad].compactMap { $0 }
        var selected: [Sample] = []
        for sample in extrema + boundaries where !selected.contains(where: { $0.index == sample.index }) {
            selected.append(sample)
            if selected.count == Self.slots { break }
        }
        for sample in selected.sorted(by: { $0.index < $1.index }) {
            let gaps = sample.breaks
            points.append(
                HistoryPoint(
                    sample.reading, interrupted: gaps.interruption > plotted, powerGap: gaps.power > plotted,
                    systemGap: gaps.system > plotted, skippedSource: gaps.source > plotted,
                    skippedLimit: gaps.limit > plotted))
            plotted = sample.index
        }
        boundaries.removeAll(keepingCapacity: true)
        first = nil
        low = nil
        high = nil
        lowPower = nil
        highPower = nil
        lowLoad = nil
        highLoad = nil
    }
}
