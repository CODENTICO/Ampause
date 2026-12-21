import AppKit
import SwiftUI
import Testing

@testable import Ampause
@testable import PowerKit

@Test func headerOnlyShowsMeasuredChargingPower() {
    let hidden: [ChargeStatus] = [
        .discharging, .adapterPower, .limitReached, .idle, .starting, .full, .charging(milliwatts: nil),
        .drainingOnAC(milliwatts: 5_000),
    ]
    for status in hidden {
        #expect(status.headerTitle == nil)
    }
    #expect(
        ChargeStatus.charging(milliwatts: 25_000).headerTitle == expectedText("Charging · 25 W", "Заряжается · 25 Вт"))
    #expect(ChargeStatus.charging(milliwatts: 800).headerTitle == expectedText("Charging · <1 W", "Заряжается · <1 Вт"))
}

@MainActor @Test func compactHeaderFitsWithoutTruncation() throws {
    _ = NSApplication.shared
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    var power: Int?
    client.inputs.telemetry = { PowerReading(updated: Date(), load: nil, chargingMW: power) }
    let model = ChargeViewModel(testing: client)

    func check(_ expected: ChargeStatus) {
        model.refresh()
        #expect(model.readings.status == expected)
        // Measure the ideal width before the panel can shrink or truncate the status.
        let header = ChargeHeader(
            readings: model.readings, indicator: model.chargeIndicator, openSettings: { model.openSettings?() })
        let size = NSHostingView(rootView: header.fixedSize()).fittingSize
        #expect(size.width <= PanelSurface.width - 2 * PanelSurface.horizontalInset)
        #expect(size.height == 54)
    }

    hw.online = false
    hw.level = 9
    check(.discharging)
    hw.online = true
    hw.level = 83
    check(.limitReached)
    hw.values[.active] = 0
    hw.level = 99
    model.readings.didApply(.fullOnce)
    check(.starting)
    hw.charging = true
    power = 140_000
    check(.charging(milliwatts: power))
    hw.level = 100
    hw.charging = false
    power = nil
    check(.full)
    power = -141_000
    check(.drainingOnAC(milliwatts: 141_000))
}
