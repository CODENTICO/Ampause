import AppKit
import IOKit.ps
import PowerKit
import Testing

@testable import Ampause
@testable import PowerSystem

@Test func identifyComputerWithoutUsingBatteryPresence() {
    for product in ["Mac mini (2024)", "Mac Studio", "Mac Pro", "iMac (24-inch)", "iMac Pro"] {
        #expect(MacFamily(productName: product) == .desktop)
    }
    for product in ["MacBook", "MacBook Air", "MacBook Pro (14-inch, Nov 2024)"] {
        #expect(MacFamily(productName: product) == .notebook)
    }
    for product in ["", "Mac16,8", "VirtualMac2,1"] {
        #expect(MacFamily(productName: product) == .unknown)
    }
}

@MainActor @Test func desktopNoticeHasOnlyQuit() {
    _ = NSApplication.shared
    let alert = AppDelegate.desktopAlert()
    #expect(
        alert.messageText
            == expectedText("Ampause is designed for MacBook", "Приложение Ampause предназначено для MacBook"))
    #expect(alert.buttons.map(\.title) == [expectedText("Quit", "Завершить")])
}

@Test func distinguishMissingAndInvalidBattery() throws {
    let internalSource: [String: Any] = [
        kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSCurrentCapacityKey: 83,
        kIOPSIsPresentKey: true, kIOPSPowerSourceStateKey: kIOPSACPowerValue,
        kIOPSIsChargingKey: false,
    ]
    var ups = internalSource
    ups[kIOPSTypeKey] = kIOPSUPSType
    var absent = internalSource
    absent[kIOPSIsPresentKey] = false
    #expect(throws: ControlError.batteryMissing) { try Battery.read(from: []) }
    #expect(throws: ControlError.batteryMissing) { try Battery.read(from: [ups, absent]) }
    #expect(try Battery.read(from: [ups, absent, internalSource]).percent == 83)
    for key in [kIOPSCurrentCapacityKey, kIOPSIsChargingKey, kIOPSPowerSourceStateKey, kIOPSIsPresentKey] {
        var partial = internalSource
        partial[key] = nil
        #expect(throws: ControlError.batteryData) { try Battery.read(from: [partial]) }
    }
    var invalid = internalSource
    invalid[kIOPSCurrentCapacityKey] = 101
    #expect(throws: ControlError.batteryData) { try Battery.read(from: [invalid]) }
    invalid = internalSource
    invalid[kIOPSInternalFailureKey] = true
    #expect(throws: ControlError.batteryData) { try Battery.read(from: [invalid]) }
}

@MainActor @Test func clearDataAndRecoverAfterReadFailures() throws {
    let hw = TestHardware()
    var settingsReads = 0
    var power = PowerClient.simulated(hw)
    power.settings = {
        settingsReads += 1
        return try PowerSettings(reading: hw)
    }
    let model = ChargeViewModel(power: power)
    var shownPercent: Int?
    model.onRefresh = { [weak model] in shownPercent = model?.menuBarState.level }
    model.refresh()
    #expect(shownPercent == 80)
    model.choose(91)
    model.readings.refreshHealth()
    hw.batteryError = .batteryMissing
    model.refresh()
    #expect(settingsReads == 1)
    #expect(model.readings.errorMessage == expectedText("No battery detected.", "Аккумулятор не обнаружен."))
    #expect(model.readings.current?.source == nil && model.readings.current?.settings == nil)
    #expect(model.readings.runtime == nil && model.readings.health.maximumCapacity == nil && model.draft == nil)
    #expect(shownPercent == nil)
    #expect(!model.panel.canTopUp && !model.panel.canDischarge)
    model.apply(.limit(85))
    #expect(!model.busy)
    hw.batteryError = nil
    hw.controllerError = .unavailable
    model.refresh()
    #expect(
        model.readings.errorMessage
            == expectedText("The power controller is unavailable.", "Контроллер питания недоступен."))
    #expect(model.readings.current?.source == nil && model.readings.current?.settings == nil && shownPercent == nil)
    hw.controllerError = nil
    hw.level = 52
    model.refresh()
    #expect(shownPercent == 52)
    #expect(model.readings.errorMessage == nil && model.panel.canTopUp)
    model.apply(.limit(90))
    hw.batteryError = .batteryData
    model.refresh()
    #expect(shownPercent == nil && model.readings.current?.settings == nil)
    #expect(
        model.readings.errorMessage == expectedText("Battery data is unavailable.", "Данные аккумулятора недоступны."))
}

@Test func missingBatteryBlocksNewWritesButAllowsRecovery() throws {
    let hw = TestHardware()
    let controller = Controller(hw)
    hw.batteryError = .batteryMissing
    for command in [Command.battery, .batteryHour, .fullOnce, .limit(85), .limit(100)] {
        #expect(throws: ControlError.batteryMissing) { try controller.apply(command) }
    }
    #expect(hw.writes.isEmpty)
    let original = hw.values
    for command in [Command.fullOnce, .batteryHour] {
        hw.batteryError = nil
        try controller.apply(command)
        hw.batteryError = .batteryData
        try controller.monitor()
        #expect(hw.values == original)
        #expect(!controller.needsMonitoring)
    }
}
