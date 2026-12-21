import Foundation

package struct RuntimeEstimate: Equatable, Sendable {
    package let minutes: Int
    package let averageWatts: Double?
    package let interval: TimeInterval

    package init(minutes: Int, averageWatts: Double?, interval: TimeInterval) {
        self.minutes = minutes
        self.averageWatts = averageWatts
        self.interval = interval
    }
}

package struct RuntimeMeter {
    package init() {}

    private var samples: [LoadSample] = []
    private var window = PowerSampleWindow()
    package var collecting: Bool { !samples.isEmpty }

    package mutating func estimate(
        onAC: Bool, systemSeconds: TimeInterval, sample: LoadSample?,
        now: Date = Date()
    ) -> RuntimeEstimate? {
        if window.observe(onAdapter: onAC, now: now) { samples.removeAll() }
        // macOS returns negative sentinel values on AC and before it has an estimate.
        if !onAC, systemSeconds.isFinite, systemSeconds > 0, systemSeconds <= 7 * 86400 {
            samples.removeAll()
            return RuntimeEstimate(minutes: max(1, Int((systemSeconds / 60).rounded())), averageWatts: nil, interval: 0)
        }
        guard let sample, (1...30_000).contains(sample.remainingMAh),
            (3_000...25_000).contains(sample.voltageMV), sample.accumulatedLoad >= 0,
            sample.count >= 0, window.contains(sample.updated, now: now)
        else {
            samples.removeAll()
            return nil
        }

        // The registry can publish just once a minute. Re-reading a snapshot
        // must never give its instantaneous power more weight.
        if let last = samples.last,
            sample.updated < last.updated || sample.count < last.count || sample.accumulatedLoad < last.accumulatedLoad
                || sample.updated.timeIntervalSince(last.updated) > PowerSampleWindow.maxAge
        {
            samples.removeAll()
        }
        if samples.last?.count != sample.count {
            samples.append(sample)
        }
        guard let latest = samples.last else { return nil }
        samples.removeAll { latest.updated.timeIntervalSince($0.updated) > 300 }
        guard let first = samples.first else { return nil }
        let interval = latest.updated.timeIntervalSince(first.updated)
        let count = latest.count - first.count
        guard interval >= 45, count >= 2 else { return nil }
        // Each underlying reading contributes once, even if the panel was closed.
        let meanMW = Double(latest.accumulatedLoad - first.accumulatedLoad) / Double(count)
        guard (500...300_000).contains(meanMW) else {
            samples = [latest]
            return nil
        }
        // mAh × mV / 1000 = mWh.
        let duration = (sample.remainingMAh * sample.voltageMV / 1000) / meanMW * 60
        guard duration > 0, duration <= 7 * 1440 else { return nil }
        let step = duration > 30 ? 5.0 : 1.0
        return RuntimeEstimate(
            minutes: max(1, Int((duration / step).rounded() * step)),
            averageWatts: meanMW / 1000, interval: interval)
    }
}
