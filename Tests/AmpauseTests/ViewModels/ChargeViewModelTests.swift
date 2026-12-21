import Foundation
import PowerKit
import Testing

@testable import Ampause

@MainActor
func waitForCommand(_ model: ChargeViewModel) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(2))
    while model.busy && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(!model.busy)
}

@MainActor @Test func draftChangesOnlyApplyOnceConfirmed() async throws {
    let hardware = TestHardware()
    let model = ChargeViewModel(testing: .simulated(hardware))
    model.refresh()
    #expect(model.panel.controls == .options)
    model.choose(91)
    #expect(model.panel.controls == .confirm(91))
    #expect(hardware.writes.isEmpty)
    model.resetDraft()
    model.confirmLimit()
    #expect(hardware.writes.isEmpty)
    model.choose(90)
    model.confirmLimit()
    model.confirmLimit()
    model.apply(.limit(65))
    #expect(model.panel.limitLocked && model.panel.controls == .confirm(90))
    #expect(model.panel.limit == 80 && model.panel.selected == 90)
    try await waitForCommand(model)
    #expect(model.panel.limit == 90 && model.draft == nil && model.pendingLimit == nil)
    #expect(model.readings.status == .starting)
    #expect(hardware.writes == [.active, .upper, .lower, .active])
}

@MainActor @Test(arguments: [81, 82, 91, 100])
func sliderShowsChargingUntilPowerArrives(_ target: Int) async throws {
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    var charging = false
    var milliwatts: Int?
    client.inputs.battery = { Battery(percent: hw.level, onAC: hw.online, charging: charging) }
    client.inputs.telemetry = { PowerReading(updated: Date(), load: nil, chargingMW: milliwatts) }
    let model = ChargeViewModel(testing: client)
    model.refresh()
    model.choose(target)
    #expect(model.readings.status == .limitReached)
    model.confirmLimit()
    try await waitForCommand(model)
    #expect(model.readings.status == .starting)
    #expect(model.readings.status.title == expectedText("Charging", "Заряжается"))
    charging = true
    model.refresh()
    #expect(model.readings.status == .starting)
    milliwatts = 45_000
    model.refresh()
    #expect(model.readings.status == .charging(milliwatts: 45_000))

    model.choose(hw.level)
    model.confirmLimit()
    try await waitForCommand(model)
    // A real positive reading takes precedence until the charger actually stops.
    #expect(model.readings.status == .charging(milliwatts: 45_000))
    charging = false
    milliwatts = 0
    model.refresh()
    #expect(model.readings.status == .limitReached)
}

@MainActor @Test func newTargetUsesBatteryLevelEvenWhenPreviousLimitWasHigher() async throws {
    let hw = TestHardware()
    hw.values[.active] = 0
    var client = PowerClient.simulated(hw)
    client.inputs.battery = { Battery(percent: hw.level, onAC: true, charging: true) }
    let model = ChargeViewModel(testing: client)
    model.refresh()
    #expect(model.panel.limit == 100)
    #expect(model.readings.status == .charging(milliwatts: nil))
    model.choose(90)
    model.confirmLimit()
    try await waitForCommand(model)
    #expect(model.readings.status == .starting)
    model.choose(75)
    model.confirmLimit()
    try await waitForCommand(model)
    #expect(model.readings.status == .limitReached)
}

@MainActor @Test func temporaryModesRestoreTheCorrectControls() async throws {
    let hardware = TestHardware()
    let model = ChargeViewModel(testing: .simulated(hardware))
    model.refresh()
    model.apply(.fullOnce)
    #expect(model.panel.controls == .applying)
    try await waitForCommand(model)
    #expect(model.panel.controls == .restoreLimit)
    #expect(model.panel.limitLocked && model.panel.limit == 80)
    model.apply(.cancelFull)
    try await waitForCommand(model)
    #expect(!model.panel.limitLocked && model.readings.status == .limitReached)
    model.apply(.batteryHour)
    try await waitForCommand(model)
    #expect(model.panel.controls == .restoreAdapter)
    #expect(model.resumeAt != nil && !model.readings.onAdapter)
    model.apply(.mains)
    try await waitForCommand(model)
    #expect(model.panel.controls == .options)
    #expect(model.resumeAt == nil && model.readings.onAdapter)
}

@MainActor @Test(arguments: [60, 90, 100])
func authorizationFailurePreservesLimitAndClearsPendingState(_ target: Int) async throws {
    let hardware = TestHardware()
    var client = PowerClient.simulated(hardware)
    client.perform = { _ in throw ControlError.cancelled }
    let model = ChargeViewModel(testing: client)
    model.refresh()
    model.choose(target)
    model.confirmLimit()
    try await waitForCommand(model)
    #expect(model.panel.limit == 80 && model.draft == nil && model.pendingLimit == nil)
    #expect(model.panel.controls == .options)
    #expect(model.readings.status == .limitReached)
    #expect(model.actionError == ControlError.cancelled.message)
    #expect(hardware.writes.isEmpty)
}

@MainActor @Test func hiddenForecastStillReadsSystemEstimate() throws {
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let hardware = TestHardware()
    hardware.online = false
    var client = PowerClient.simulated(hardware)
    client.inputs.timeRemaining = { 7200 }
    let model = ChargeViewModel(preferences: PreferencesViewModel(defaults: store), power: client)
    model.refresh()
    #expect(!model.preferences.showRuntime && model.readings.runtime?.minutes == 120)
    model.preferences.showRuntime = true
    #expect(model.readings.runtimeText == expectedText("≈ 2 hr", "≈ 2 ч"))
    #expect(model.panel.controls == .unavailable)
}

@MainActor @Test func invalidDraftAndMissingControllerNeverStartCommands() async throws {
    let device = TestHardware()
    let model = ChargeViewModel(testing: .simulated(device))
    model.refresh()
    model.choose(101)
    model.confirmLimit()
    #expect(!model.busy && model.draft == nil)
    model.choose(85)
    device.controllerError = .unavailable
    model.refresh()
    #expect(model.readings.current == nil && model.draft == nil)
    model.confirmLimit()
    #expect(!model.busy && device.writes.isEmpty)
}

@MainActor @Test func systemErrorDetailsStayPrivate() async throws {
    let device = TestHardware()
    var client = PowerClient.simulated(device)
    let marker = UUID().uuidString
    client.perform = { _ in
        throw NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: marker])
    }
    let model = ChargeViewModel(testing: client)
    model.refresh()
    model.apply(.fullOnce)
    try await waitForCommand(model)
    let message = try #require(model.actionError)
    #expect(!message.contains(marker))
    #expect(message == localized("The operation failed. Try again."))
}

@MainActor @Test func fullBatteryShowsDisabledTopUpWithoutCallingHelper() {
    let hw = TestHardware()
    hw.level = 100
    let model = ChargeViewModel(testing: .simulated(hw))
    for active in [0, 2] {
        hw.values[.active] = active
        for online in [false, true] {
            hw.online = online
            model.refresh()
            #expect(model.panel.showsTopUp && !model.panel.canTopUp)
            model.apply(.fullOnce)
            #expect(!model.busy && hw.writes.isEmpty)
        }
    }
    hw.level = 99
    model.refresh()
    #expect(model.panel.showsTopUp && model.panel.canTopUp)
}

@MainActor @Test func thresholdHintIsAbsentWhileEditingAndAfterConfirmation() async throws {
    let hw = TestHardware()
    let model = ChargeViewModel(testing: .simulated(hw))
    model.refresh()
    #expect(model.panel.limitHint == nil)
    model.choose(91)
    #expect(model.panel.limitHint == nil)
    model.confirmLimit()
    try await waitForCommand(model)
    #expect(model.panel.limitHint == nil && hw.values[.lower] == 89)
    model.choose(100)
    #expect(model.panel.limitHint == localized("Charge to 100% without a limit"))
    model.resetDraft()
    model.apply(.fullOnce)
    try await waitForCommand(model)
    #expect(model.panel.limitHint == localized("The \(91)% limit returns after a full charge."))
}

@MainActor @Test func unconfirmedSwitchKeepsAdapterControlsAndLimit() async throws {
    let hw = TestHardware()
    hw.level = 83
    hw.sourceFollowsAdapter = false
    let model = ChargeViewModel(testing: .simulated(hw))
    model.refresh()
    model.apply(.batteryHour)
    try await waitForCommand(model)
    #expect(model.actionError == ControlError.batteryUnconfirmed.message)
    #expect(model.readings.onAdapter && model.resumeAt == nil)
    #expect(model.panel.controls == .options && model.panel.limit == 80)
    #expect(model.readings.status == .limitReached)
    #expect(hw.writes == [.adapter, .adapter])
}

@MainActor @Test func panelAndControllerAgreeOnAvailableCommands() throws {
    let hw = TestHardware()
    let model = ChargeViewModel(testing: .simulated(hw))
    for level in [19, 20, 21, 79, 80, 99, 100] {
        for enabled in [false, true] {
            for online in [false, true] {
                for limited in [false, true] {
                    hw.level = level
                    hw.online = online
                    hw.sourceFollowsAdapter = false
                    hw.values[.adapter] = enabled ? 0 : 1
                    hw.values[.active] = limited ? 2 : 0
                    model.refresh()
                    let state = model.panel
                    #expect(state.canDischarge == (online && enabled && level > 20))
                    #expect(state.canTopUp == (online && enabled && limited && level < 100))
                    let original = hw.values
                    for command in [Command.battery, .fullOnce] {
                        let control = Controller(hw, waitForAdapter: {})
                        // The hardware can lag behind the source when the adapter is disabled.
                        hw.sourceFollowsAdapter = enabled
                        let success = (try? control.apply(command)) != nil
                        #expect(success == (command == .battery ? state.canDischarge : state.canTopUp))
                        try control.apply(.finish)
                        #expect(hw.values == original)
                    }
                }
            }
        }
    }
}
