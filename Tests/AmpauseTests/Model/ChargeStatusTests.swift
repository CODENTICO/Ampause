import Foundation
import Testing

@testable import Ampause
@testable import PowerKit

@Test func topUpStartsImmediatelyAndStopsAtRestoredLimit() throws {
    let hw = TestHardware()
    hw.level = 83
    let control = Controller(hw)
    var monitor = ChargeMonitor()
    let idle = try hw.battery()
    let charging = Battery(percent: 83, onAC: true, charging: true)
    let reading = PowerReading(updated: Date(), load: nil, chargingMW: 44_954)
    let limited = try PowerSettings(reading: hw)
    try control.apply(.fullOnce)
    let unlimited = try PowerSettings(reading: hw)
    monitor.didApply(.fullOnce, now: reading.updated.addingTimeInterval(-1))
    monitor.update(idle, settings: unlimited, reading: nil)
    #expect(monitor.status == .starting)
    #expect(monitor.status.title == expectedText("Charging", "Заряжается"))
    #expect(monitor.status.isCharging)
    monitor.update(charging, settings: unlimited, reading: reading)
    #expect(monitor.status.isCharging)
    #expect(monitor.status.title == expectedText("Charging · 45 W", "Заряжается · 45 Вт"))
    monitor.update(idle, settings: unlimited, reading: reading)
    #expect(monitor.status == .idle)
    try control.apply(.cancelFull)
    monitor.didApply(.cancelFull)
    let restored = try PowerSettings(reading: hw)
    #expect(restored == limited)
    monitor.update(charging, settings: restored, reading: reading)
    #expect(monitor.status == .limitReached)
    #expect(!monitor.status.isCharging)
    let retry = reading.updated.addingTimeInterval(1)
    monitor.didApply(.fullOnce, now: retry)
    monitor.update(charging, settings: unlimited, reading: reading, now: retry)
    #expect(monitor.status == .starting)
    #expect(monitor.status.title == expectedText("Charging", "Заряжается"))
    let later = PowerReading(updated: reading.updated.addingTimeInterval(60), load: nil, chargingMW: 41_001)
    monitor.update(charging, settings: unlimited, reading: later, now: later.updated)
    #expect(monitor.status.title == expectedText("Charging · 41 W", "Заряжается · 41 Вт"))
}

@Test(arguments: [Command.fullOnce, .limit(100), .limit(90), .limit(85), .limit(84)])
func sameChargeFeedbackAfterRaisingLimit(_ command: Command) throws {
    let hw = TestHardware()
    hw.level = 83
    let source = try hw.battery()
    let before = try PowerSettings(reading: hw)
    try Controller(hw).apply(command)
    let after = try PowerSettings(reading: hw)
    let now = Date()
    let previous = PowerReading(updated: now.addingTimeInterval(-15), load: nil, chargingMW: 45_000)
    var monitor = ChargeMonitor()
    monitor.update(source, settings: before, reading: previous, now: now)
    #expect(monitor.status == .limitReached)
    monitor.didApply(command, now: now)
    monitor.update(source, settings: after, reading: previous, now: now)
    #expect(monitor.status == .starting)
    #expect(monitor.status.title == expectedText("Charging", "Заряжается"))
    #expect(monitor.status.isCharging)

    var noUpdate = monitor
    noUpdate.update(source, settings: after, reading: previous, now: now.addingTimeInterval(65))
    #expect(noUpdate.status == .idle)
    var unplugged = monitor
    unplugged.update(Battery(percent: 83, onAC: false, charging: false), settings: after, reading: nil, now: now)
    #expect(unplugged.status == .discharging)
    unplugged.update(source, settings: after, reading: nil, now: now)
    #expect(unplugged.status == .idle)
    var cancelled = monitor
    cancelled.update(source, settings: before, reading: previous, now: now)
    #expect(cancelled.status == .limitReached)
    let later = now.addingTimeInterval(5)
    let missingPower = PowerReading(updated: later, load: nil, chargingMW: nil)
    let charging = Battery(percent: 83, onAC: true, charging: true)
    monitor.update(source, settings: after, reading: missingPower, now: later)
    #expect(monitor.status == .starting)
    monitor.update(charging, settings: after, reading: missingPower, now: later)
    #expect(monitor.status == .starting)
    var noPower = monitor
    noPower.update(charging, settings: after, reading: missingPower, now: now.addingTimeInterval(65))
    #expect(noPower.status == .charging(milliwatts: nil))
    let power = PowerReading(updated: later, load: nil, chargingMW: 39_800)
    monitor.update(charging, settings: after, reading: power, now: later)
    #expect(monitor.status.title == expectedText("Charging · 40 W", "Заряжается · 40 Вт"))
}

@Test func onlyExplicitRequestsStartFeedbackInsideResumeBand() throws {
    let hw = TestHardware()
    hw.level = 83
    var monitor = ChargeMonitor()
    try Controller(hw).apply(.limit(84))
    let settings = try PowerSettings(reading: hw)
    let battery = try hw.battery()
    monitor.update(battery, settings: settings, reading: nil)
    #expect(monitor.status == .idle)
    monitor.didApply(.limit(84))
    monitor.update(battery, settings: settings, reading: nil)
    #expect(monitor.status == .starting)
    monitor.didApply(.cancelFull)
    monitor.update(battery, settings: settings, reading: nil)
    #expect(monitor.status == .idle)
}

@Test func chargingDisplayUsesMeasuredPowerBeforeLimits() throws {
    let hw = TestHardware()
    let limited = try PowerSettings(reading: hw)
    var monitor = ChargeMonitor()
    let power = PowerReading(updated: Date(), load: nil, chargingMW: 45_266)
    let below = Battery(percent: 75, onAC: true, charging: true)
    monitor.update(below, settings: limited, reading: power)
    #expect(monitor.status.title == expectedText("Charging · 45 W", "Заряжается · 45 Вт"))
    monitor.update(below, settings: limited, reading: nil)
    #expect(monitor.status.title == expectedText("Charging", "Заряжается"))
    monitor.update(below, settings: limited, reading: power, now: power.updated.addingTimeInterval(180))
    #expect(monitor.status.title == expectedText("Charging", "Заряжается"))
    monitor.update(Battery(percent: 80, onAC: true, charging: true), settings: limited, reading: power)
    #expect(monitor.status == .charging(milliwatts: 45_266))
    monitor.update(Battery(percent: 100, onAC: true, charging: false), settings: limited, reading: power)
    #expect(monitor.status == .full)
    monitor.update(Battery(percent: 83, onAC: false, charging: true), settings: limited, reading: power)
    #expect(monitor.status == .discharging)
    hw.values[.adapter] = 1
    monitor.update(below, settings: try PowerSettings(reading: hw), reading: power)
    #expect(monitor.status == .discharging)
}

@Test func signedBatteryPowerPreservesDischargeAndIdle() {
    #expect(PowerReading.batteryPower(batteryMW: 44_954, voltageMV: nil, currentMA: nil) == 44_954)
    #expect(PowerReading.batteryPower(batteryMW: nil, voltageMV: 12_804, currentMA: 3_511) == 44_954)
    #expect(PowerReading.batteryPower(batteryMW: nil, voltageMV: 12_804, currentMA: -3_511) == -44_954)
    #expect(PowerReading.batteryPower(batteryMW: -1, voltageMV: 12_804, currentMA: 3_511) == -1)
    #expect(PowerReading.batteryPower(batteryMW: 0, voltageMV: nil, currentMA: nil) == 0)
    #expect(PowerReading.batteryPower(batteryMW: Int64.max, voltageMV: nil, currentMA: nil) == nil)
    #expect(ChargeStatus.charging(milliwatts: 470).title == expectedText("Charging · <1 W", "Заряжается · <1 Вт"))
}

@Test func pluggingInWaitsForANewMeterSample() throws {
    let settings = try PowerSettings(reading: TestHardware())
    let unplugged = Battery(percent: 56, onAC: false, charging: false)
    let plugged = Battery(percent: 56, onAC: true, charging: false)
    let charging = Battery(percent: 56, onAC: true, charging: true)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let before = PowerReading(updated: now.addingTimeInterval(-15), load: nil, batteryMW: -17_966, adapterMW: 919)
    var monitor = ChargeMonitor()
    monitor.update(unplugged, settings: settings, reading: before, now: before.updated)
    #expect(monitor.status == .discharging)
    #expect(monitor.batteryMW == -17_966)
    monitor.update(plugged, settings: settings, reading: before, now: now)
    #expect(monitor.status == .idle)
    #expect(monitor.batteryMW == nil)
    let ambiguous = PowerReading(updated: now, load: nil, batteryMW: -17_966, adapterMW: 919)
    monitor.update(charging, settings: settings, reading: ambiguous, now: now.addingTimeInterval(30))
    #expect(monitor.status == .charging(milliwatts: nil))
    let after = PowerReading(updated: now.addingTimeInterval(45), load: nil, batteryMW: 36_936, adapterMW: 67_557)
    monitor.update(charging, settings: settings, reading: after, now: after.updated)
    #expect(monitor.status == .charging(milliwatts: 36_936))

    // A quick reconnect must not reuse even a plausible positive wattage.
    monitor.update(unplugged, settings: settings, reading: after, now: now.addingTimeInterval(46))
    #expect(monitor.status == .discharging)
    monitor.update(charging, settings: settings, reading: after, now: now.addingTimeInterval(47))
    #expect(monitor.status == .charging(milliwatts: nil))
    let drain = PowerReading(updated: now.addingTimeInterval(48), load: nil, batteryMW: -2_000, adapterMW: 12_000)
    monitor.update(plugged, settings: settings, reading: drain, now: drain.updated)
    #expect(monitor.status == .drainingOnAC(milliwatts: 2_000))
}

@Test(arguments: [true, false])
func launchingWhileChargingIgnoresCachedDischarge(initialReading: Bool) {
    let charging = Battery(percent: 56, onAC: true, charging: true)
    let now = Date()
    let cached = PowerReading(updated: now.addingTimeInterval(-15), load: nil, batteryMW: -17_966, adapterMW: 919)
    var monitor = ChargeMonitor()
    monitor.update(charging, settings: nil, reading: initialReading ? cached : nil, now: now)
    #expect(monitor.status == .charging(milliwatts: nil))
    for delay in [4.0, 30.0] {
        monitor.update(charging, settings: nil, reading: cached, now: now.addingTimeInterval(delay))
        #expect(monitor.status == .charging(milliwatts: nil))
    }
    let fresh = PowerReading(updated: now.addingTimeInterval(45), load: nil, chargingMW: 36_936)
    monitor.update(charging, settings: nil, reading: fresh, now: fresh.updated)
    #expect(monitor.status == .charging(milliwatts: 36_936))
}

@Test func switchingTheAdapterBackOnInvalidatesBatteryReadings() throws {
    let hw = TestHardware()
    let source = Battery(percent: 85, onAC: true, charging: false)
    let now = Date()
    let stale = PowerReading(updated: now, load: nil, batteryMW: -9_000, adapterMW: 0)
    var monitor = ChargeMonitor()
    hw.values[.adapter] = 1
    monitor.update(source, settings: try PowerSettings(reading: hw), reading: stale, now: now)
    #expect(monitor.status == .discharging)
    hw.values[.adapter] = 0
    let enabled = try PowerSettings(reading: hw)
    monitor.update(source, settings: enabled, reading: nil, now: now.addingTimeInterval(1))
    monitor.update(source, settings: enabled, reading: stale, now: now.addingTimeInterval(2))
    #expect(monitor.status == .limitReached)
    let fresh = PowerReading(updated: now.addingTimeInterval(3), load: nil, batteryMW: 0, adapterMW: 12_000)
    monitor.update(source, settings: enabled, reading: fresh, now: fresh.updated)
    #expect(monitor.status == .adapterPower)
}

@Test func freshPowerFlowOverridesTheLimit() throws {
    let hw = TestHardware()
    let active = try PowerSettings(reading: hw)
    let plugged = Battery(percent: 94, onAC: true, charging: false)
    let now = Date()
    var monitor = ChargeMonitor()
    func sample(_ battery: Int?, _ input: Int?) -> PowerReading {
        PowerReading(updated: now, load: nil, batteryMW: battery, adapterMW: input)
    }
    monitor.update(plugged, settings: active, reading: sample(-8_700, 170), now: now)
    #expect(monitor.status == .drainingOnAC(milliwatts: 8_700))
    monitor.update(plugged, settings: active, reading: sample(-5_100, 21_500), now: now)
    #expect(monitor.status == .drainingOnAC(milliwatts: 5_100))
    monitor.update(plugged, settings: active, reading: sample(-90, 8_400), now: now)
    #expect(monitor.status == .adapterPower)
    monitor.update(plugged, settings: active, reading: sample(0, 0), now: now)
    #expect(monitor.status == .limitReached)
    monitor.update(plugged, settings: active, reading: sample(nil, 8_400), now: now)
    #expect(monitor.status == .limitReached)
    monitor.update(plugged, settings: active, reading: sample(-8_700, 170), now: now.addingTimeInterval(151))
    #expect(monitor.status == .limitReached)
    monitor.didApply(.limit(80), now: now.addingTimeInterval(1))
    monitor.update(plugged, settings: active, reading: sample(-8_700, 170), now: now.addingTimeInterval(2))
    #expect(monitor.status == .limitReached)
    monitor.update(
        Battery(percent: 75, onAC: false, charging: false), settings: active, reading: sample(0, 12_000), now: now)
    #expect(monitor.status == .discharging)
}
