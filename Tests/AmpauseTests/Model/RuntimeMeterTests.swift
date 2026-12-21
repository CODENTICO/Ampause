import Foundation
import PowerKit
import Testing

@testable import Ampause

private let start = Date(timeIntervalSince1970: 1_797_413_979)

private func sample(_ seconds: Int, _ total: Int64, count: Int64? = nil) -> LoadSample {
    LoadSample(
        remainingMAh: 4_000, voltageMV: 12_000, accumulatedLoad: total,
        count: count ?? Int64(seconds), updated: start.addingTimeInterval(Double(seconds)))
}

extension RuntimeMeter {
    fileprivate mutating func record(_ sample: LoadSample, onAC: Bool = true, delay: Double = 0) -> RuntimeEstimate? {
        estimate(
            onAC: onAC, systemSeconds: onAC ? -2 : -1,
            sample: sample, now: sample.updated.addingTimeInterval(delay))
    }
}

@Test func observedPowerSpikeAndRepeatedReads() throws {
    var meter = RuntimeMeter()
    // The instantaneous readings went from 17.46 W to 36.99 W while
    // the two one-minute averages stayed close to 21 W.
    let first = sample(0, 479_723_099, count: 90_781)
    for delay in stride(from: 0.0, through: 56, by: 4) {
        #expect(meter.record(first, delay: delay) == nil)
    }
    #expect(meter.collecting)
    let second = sample(60, 480_993_567, count: 90_840)
    let firstEstimate = meter.record(second)
    let initial = try #require(firstEstimate)
    for delay in stride(from: 0.0, through: 56, by: 4) {
        #expect(meter.record(second, delay: delay) == initial)
    }
    let last = sample(120, 482_235_008, count: 90_900)
    let lastEstimate = meter.record(last)
    let estimate = try #require(lastEstimate)
    #expect(estimate.averageWatts == Double(2_511_909) / 119 / 1000)
    #expect(abs(estimate.minutes - initial.minutes) <= 5)
    var closed = RuntimeMeter()
    _ = closed.record(first)
    #expect(closed.record(last) == estimate)
}

@Test func loadWindowAndSourceChanges() {
    var meter = RuntimeMeter()
    #expect(meter.record(sample(0, 0)) == nil)
    #expect(meter.record(sample(5, 40_000)) == nil)
    #expect(meter.record(sample(60, 480_000))?.formatted == expectedText("≈ 6 hr", "≈ 6 ч"))
    for minute in 2...6 {
        let next = meter.record(sample(minute * 60, 480_000 + Int64(minute - 1) * 960_000))
        if minute == 2 { #expect(next?.minutes == 240) }
        if minute == 6 {
            #expect(next?.minutes == 180)
            #expect(next?.interval == 300)
        }
    }
    #expect(meter.record(sample(370, 5_400_000), onAC: false) == nil)
    #expect(meter.record(sample(430, 5_880_000), onAC: false)?.minutes == 360)
    let system = meter.estimate(onAC: false, systemSeconds: 8100, sample: nil)
    #expect(system?.formatted == expectedText("≈ 2 hr 15 min", "≈ 2 ч 15 мин"))
    #expect(system?.averageWatts == nil)
    #expect(!meter.collecting)
    #expect(meter.record(sample(440, 6_000_000)) == nil)
}

@Test func discardExpiredOrResetCounters() {
    var meter = RuntimeMeter()
    _ = meter.record(sample(0, 0))
    #expect(meter.record(sample(60, 480_000))?.minutes == 360)
    #expect(meter.record(sample(600, 4_800_000)) == nil)
    #expect(meter.record(sample(660, 200_000, count: 12)) == nil)
    #expect(meter.record(sample(720, 680_000, count: 72))?.minutes == 360)
    #expect(meter.record(sample(720, 680_000, count: 72), delay: 200) == nil)
    #expect(!meter.collecting)
    #expect(meter.record(sample(990, 1_000_000)) == nil)
    #expect(meter.record(sample(930, 900_000)) == nil)
}

@Test func staleLoadAfterSourceChangeCannotSeedANewEstimate() {
    var meter = RuntimeMeter()
    let old = sample(0, 0)
    _ = meter.record(old, onAC: false)
    #expect(meter.record(old, delay: 50) == nil)
    #expect(meter.record(old, delay: 55) == nil)
    #expect(meter.record(sample(60, 480_000)) == nil)
    #expect(meter.record(sample(120, 1_440_000))?.minutes == 180)
}

@Test func missingAndInvalidReadings() {
    var meter = RuntimeMeter()
    #expect(meter.estimate(onAC: true, systemSeconds: -2, sample: nil) == nil)
    #expect(meter.estimate(onAC: false, systemSeconds: -1, sample: nil) == nil)
    #expect(meter.estimate(onAC: false, systemSeconds: .infinity, sample: nil) == nil)
    _ = meter.record(sample(0, 0))
    #expect(meter.record(sample(60, 0)) == nil)
    #expect(meter.record(sample(120, Int64.max)) == nil)
    #expect(meter.record(sample(180, -1)) == nil)
    #expect(!meter.collecting)
}
