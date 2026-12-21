import Foundation
import PowerKit
import Testing

@testable import Ampause

@MainActor
private struct LimitFixture {
    let suite = "test." + UUID().uuidString
    let hardware = TestHardware()
    let defaults: UserDefaults

    init(legacy: Bool = false) throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        if legacy { defaults.set(true, forKey: "launchAtLoginDefaultHandled") }
    }

    func cleanUp() { defaults.removePersistentDomain(forName: suite) }

    func launch(client: PowerClient? = nil) -> ChargeViewModel {
        let model = ChargeViewModel(
            preferences: PreferencesViewModel(defaults: defaults), power: client ?? .simulated(hardware))
        model.beginLimitManagement()
        model.refresh()
        return model
    }
}

@MainActor @Test func legacyLimitIsAdoptedWithoutWritingAndReturnsAfterQuit() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let first = f.launch()
    try await waitForCommand(first)
    #expect(!first.preferences.keepLimitOnQuit)
    #expect(first.preferences.savedLimit?.target.upper == 80)
    #expect(try first.preferences.savedLimit?.original == LimitRegisters(active: 0, upper: 80, lower: 78))
    first.resetDraft()
    first.refresh()
    #expect(f.hardware.writes.isEmpty)
    try await first.prepareToQuit()
    #expect(f.hardware.writes == [.active])
    #expect(f.hardware.values[.active] == 0)
    let next = f.launch()
    try await waitForCommand(next)
    #expect(try PowerSettings(reading: f.hardware).thresholds == Thresholds(upper: 80, lower: 78))
    next.choose(100)
    next.confirmLimit()
    try await waitForCommand(next)
    try await next.prepareToQuit()
    let third = f.launch()
    #expect(!third.busy && third.panel.limit == 100)
    #expect(third.preferences.savedLimit == nil)
    try await third.prepareToQuit()
    f.hardware.values[.active] = 2
    let later = f.launch()
    try await later.prepareToQuit()
    #expect(f.hardware.values[.active] == 2)
}

@MainActor @Test(arguments: [false, true])
func foreignLimitRestoredAcrossEditsAndRelaunch(legacy: Bool) async throws {
    let f = try LimitFixture(legacy: legacy)
    defer { f.cleanUp() }
    if legacy { f.hardware.values[.lower] = 72 }
    let original = f.hardware.values
    let first = f.launch()
    #expect(!first.busy && first.preferences.savedLimit == nil)
    first.apply(.limit(65))
    try await waitForCommand(first)
    first.apply(.limit(87))
    try await first.prepareToQuit()
    #expect(f.hardware.values == original)
    let next = f.launch()
    try await waitForCommand(next)
    #expect(next.panel.limit == 87)
    try await next.prepareToQuit()
    #expect(f.hardware.values == original)
}

@MainActor @Test func keepPreferenceAppliesImmediatelyAndCanBeReversed() async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    f.hardware.values[.lower] = 69
    let original = f.hardware.values
    let initial = f.launch()
    initial.apply(.limit(75))
    try await waitForCommand(initial)
    let writes = f.hardware.writes
    initial.setKeepLimitOnQuit(true)
    try await initial.prepareToQuit()
    #expect(f.hardware.writes == writes)
    let next = f.launch()
    #expect(!next.busy && next.preferences.keepLimitOnQuit)
    #expect(next.panel.limit == 75)
    next.setKeepLimitOnQuit(false)
    try await next.prepareToQuit()
    #expect(f.hardware.values == original)
    let last = f.launch()
    try await waitForCommand(last)
    #expect(!last.preferences.keepLimitOnQuit && last.panel.limit == 75)
}

@MainActor @Test func failedLaunchCanRetryWithoutPromptingOnEachRefresh() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    var client = PowerClient.simulated(f.hardware)
    let perform = client.perform
    var attempts = 0
    client.perform = { command in
        if case .limit = command {
            attempts += 1
            if attempts == 1 { throw ControlError.cancelled }
        }
        return try await perform(command)
    }
    f.hardware.controllerError = .unavailable
    let model = f.launch(client: client)
    #expect(attempts == 0)
    f.hardware.controllerError = nil
    model.refresh()
    try await waitForCommand(model)
    #expect(model.actionError == ControlError.cancelled.message)
    model.refresh()
    #expect(!model.busy && attempts == 1)
    await #expect(throws: ControlError.rollback) { try await model.prepareToQuit() }
    #expect(!model.busy && f.hardware.writes.isEmpty)
    model.refreshAll()
    try await waitForCommand(model)
    #expect(attempts == 2)
    try await model.prepareToQuit()
    #expect(f.hardware.values[.active] == 0)
}

@MainActor @Test func staleSettingsCannotOverwriteAnotherLimit() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let model = f.launch()
    try await waitForCommand(model)
    f.hardware.values[.lower] = 71
    model.apply(.limit(90))
    try await waitForCommand(model)
    #expect(model.actionError == ControlError.limitChanged.message)
    #expect(model.preferences.savedLimit?.target.upper == 80)
    try await model.prepareToQuit()
    let next = f.launch()
    #expect(!next.busy && next.actionError == ControlError.limitChanged.message)
    try await next.prepareToQuit()
    #expect(f.hardware.writes.isEmpty)
}

@MainActor @Test func canceledReapplicationCanBeForgottenWithoutAuthorization() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let first = f.launch()
    try await first.prepareToQuit()
    var client = PowerClient.simulated(f.hardware)
    var attempts = 0
    client.perform = { _ in
        attempts += 1
        throw ControlError.cancelled
    }
    let next = f.launch(client: client)
    try await waitForCommand(next)
    #expect(next.launchFailed && next.panel.limit == 100)
    next.choose(100)
    next.refresh()
    #expect(next.draft == 100)
    next.confirmLimit()
    #expect(!next.busy && !next.launchFailed)
    #expect(attempts == 1 && next.preferences.savedLimit == nil)
    let last = f.launch()
    #expect(!last.busy && last.panel.limit == 100)
}

@MainActor @Test func unreadableFreshInstallCannotAdoptExternalLimitLater() async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    f.hardware.controllerError = .unavailable
    let first = f.launch()
    f.defaults.set(true, forKey: LoginItemViewModel.defaultHandledKey)
    try await first.prepareToQuit()
    f.hardware.controllerError = nil
    let next = f.launch()
    try await next.prepareToQuit()
    #expect(f.hardware.writes.isEmpty && next.preferences.savedLimit == nil)
}

@MainActor @Test(arguments: [false, true])
func exitDuringTopUpObeysLastPreference(keep: Bool) async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let model = f.launch()
    try await waitForCommand(model)
    model.apply(.fullOnce)
    try await waitForCommand(model)
    #expect(model.paused?.upper == 80)
    model.setKeepLimitOnQuit(keep)
    try await waitForCommand(model)
    #expect(f.hardware.values[.active] == 0)
    try await model.prepareToQuit()
    #expect(f.hardware.values[.active] == (keep ? 2 : 0))
    #expect(model.preferences.savedLimit?.target.upper == 80)
}

@MainActor @Test func failedExitCanBeRetried() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let model = f.launch()
    try await waitForCommand(model)
    f.hardware.rejectOnce = .active
    await #expect(throws: ControlError.refused) { try await model.prepareToQuit() }
    #expect(!model.busy && model.panel.limit == 80)
    try await model.prepareToQuit()
    #expect(f.hardware.values[.active] == 0)
}

@MainActor @Test(arguments: [0, 95])
func storedInactiveSnapshotSurvivesPersistentLimitAndRelaunch(upper: Int) async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    f.hardware.values[.active] = 0
    f.hardware.values[.upper] = upper
    f.hardware.values[.lower] = upper == 0 ? 0 : 83
    let baseline = f.hardware.values
    let initial = try PowerSettings(reading: f.hardware).registers
    let first = f.launch()
    first.setKeepLimitOnQuit(true)
    first.apply(.limit(76))
    try await first.prepareToQuit()
    #expect(f.hardware.values[.active] == 2)
    let second = f.launch()
    #expect(second.preferences.savedLimit?.original == initial)
    second.setKeepLimitOnQuit(false)
    try await second.prepareToQuit()
    #expect(f.hardware.values == baseline)
}

@MainActor @Test func oldUnknownPairDoesNotWriteZeros() async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    f.defaults.set(["percent": 80, "upper": 0, "lower": 0], forKey: "sessionChargeLimit")
    let legacy = PreferencesViewModel(defaults: f.defaults)
    #expect(legacy.savedLimit?.original == nil)
    let model = f.launch()
    try await model.prepareToQuit()
    #expect(f.hardware.writes == [.active])
    #expect(try PowerSettings(reading: f.hardware).registers == LimitRegisters(active: 0, upper: 80, lower: 78))
}

@MainActor @Test func priorActivePairMigratesWithBothBounds() async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    f.defaults.set(["percent": 80, "upper": 93, "lower": 71], forKey: "sessionChargeLimit")
    let model = f.launch()
    try await model.prepareToQuit()
    #expect(try PowerSettings(reading: f.hardware).registers == LimitRegisters(active: 2, upper: 93, lower: 71))
}

@MainActor @Test func noLimitRestoresInactiveFieldsBeforeForgetting() async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    f.hardware.values[.active] = 0
    let initial = f.hardware.values
    let model = f.launch()
    model.setKeepLimitOnQuit(true)
    model.apply(.limit(69))
    try await waitForCommand(model)
    model.apply(.limit(100))
    try await waitForCommand(model)
    #expect(model.preferences.savedLimit == nil)
    #expect(f.hardware.values == initial)
    try await model.prepareToQuit()
    #expect(f.hardware.values == initial)
}

@MainActor @Test(arguments: [81, 89, 100])
func holdHigherChargeWithoutChangingTheSelectedCap(raw: Int) async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    let hw = f.hardware
    hw.values = [.active: 0, .upper: 0, .lower: 0, .adapter: 0]
    hw.level = min(100, raw + 5)
    hw.rawLevel = raw
    let before = hw.values
    let model = f.launch()
    #expect(!model.preferences.dischargeToLimit)
    model.choose(80)
    model.confirmLimit()
    try await waitForCommand(model)
    #expect(hw.values == [.active: 2, .upper: raw, .lower: 78, .adapter: 0])
    #expect(model.panel.limit == 80 && model.panel.limitHint == nil)
    #expect(model.preferences.savedLimit?.target.upper == 80)
    #expect(model.preferences.savedLimit?.holdAt == raw)
    let count = hw.writes.count
    for _ in 0..<4 { model.refresh() }
    #expect(hw.writes.count == count && !model.busy)
    try await model.prepareToQuit()
    #expect(hw.values == before)
    let next = f.launch()
    try await waitForCommand(next)
    #expect(next.panel.selected == 80 && hw.values[.upper] == raw)
    next.apply(.limit(100))
    try await waitForCommand(next)
    #expect(next.preferences.savedLimit == nil && hw.values == before)
}

@MainActor @Test func holdFollowsNaturalDischargeAndStopsAtCap() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let hw = f.hardware
    hw.level = 95
    hw.rawLevel = 90
    let model = f.launch()
    try await waitForCommand(model)
    #expect(hw.values[.upper] == 90 && model.panel.selected == 80)
    hw.online = false
    hw.rawLevel = 85
    model.refresh()
    #expect(!model.busy)
    hw.online = true
    model.refresh()
    try await waitForCommand(model)
    #expect(hw.values[.upper] == 85 && hw.values[.lower] == 78)
    hw.rawLevel = 86
    model.refresh()
    #expect(!model.busy && hw.values[.upper] == 85)
    hw.rawLevel = 80
    model.refresh()
    try await waitForCommand(model)
    #expect(hw.values[.upper] == 80 && hw.values[.lower] == 78 && model.panel.limitHint == nil)
    hw.online = false
    hw.rawLevel = 70
    model.refresh()
    hw.online = true
    model.refresh()
    #expect(!model.busy && hw.values[.upper] == 80 && hw.values[.lower] == 78)
    try await model.prepareToQuit()
    #expect(hw.values == [.active: 0, .upper: 80, .lower: 78, .adapter: 0])
}

@MainActor @Test func dischargeOptInAppliesNowAndPersistsAcrossLaunch() async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    let hw = f.hardware
    hw.level = 93
    hw.values[.active] = 0
    let model = f.launch()
    model.apply(.limit(80))
    try await waitForCommand(model)
    #expect(hw.values[.upper] == 93)
    model.setDischargeToLimit(true)
    try await waitForCommand(model)
    #expect(hw.values[.upper] == 80 && model.preferences.dischargeToLimit)
    try await model.prepareToQuit()
    let second = f.launch()
    try await waitForCommand(second)
    #expect(hw.values[.upper] == 80 && second.preferences.dischargeToLimit)
    hw.rejectOnce = .upper
    second.setDischargeToLimit(false)
    try await waitForCommand(second)
    #expect(hw.values[.upper] == 80 && second.preferences.dischargeToLimit)
    second.setDischargeToLimit(false)
    try await waitForCommand(second)
    #expect(hw.values[.upper] == 93 && !second.preferences.dischargeToLimit)
    second.setKeepLimitOnQuit(true)
    try await second.prepareToQuit()
    let next = f.launch()
    #expect(next.panel.limit == 80 && !next.busy && next.preferences.keepLimitOnQuit)
    next.setKeepLimitOnQuit(false)
    try await next.prepareToQuit()
    #expect(hw.values[.active] == 0 && hw.values[.upper] == 80)
}

@MainActor @Test func holdAfterTopUpAndExternalChange() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let hw = f.hardware
    hw.level = 89
    let model = f.launch()
    try await waitForCommand(model)
    model.apply(.fullOnce)
    try await waitForCommand(model)
    #expect(model.panel.limit == 80 && model.paused?.upper == 89)
    hw.level = 95
    model.setKeepLimitOnQuit(true)
    try await waitForCommand(model)
    #expect(hw.values[.active] == 0 && model.panel.limit == 80)
    model.apply(.cancelFull)
    try await waitForCommand(model)
    #expect(hw.values[.upper] == 95 && hw.values[.lower] == 78 && model.panel.limit == 80)
    model.setKeepLimitOnQuit(false)
    try await waitForCommand(model)
    hw.values[.lower] = 73
    hw.level = 85
    model.refresh()
    #expect(model.panel.limit == 95 && !model.busy)
    let external = hw.values
    try await model.prepareToQuit()
    #expect(hw.values == external)
}

@MainActor @Test func fullChargeResumesSelectionWithAHold() async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    let hw = f.hardware
    hw.values = [.active: 0, .upper: 0, .lower: 0, .adapter: 0]
    let initial = hw.values
    let controller = Controller(hw)
    var client = PowerClient.simulated(hw)
    client.perform = { try controller.perform($0) }
    let model = f.launch(client: client)
    model.apply(.limit(80))
    try await waitForCommand(model)
    model.apply(.fullOnce)
    try await waitForCommand(model)
    hw.level = 100
    hw.rawLevel = 96
    try controller.monitor()
    model.refresh()
    try await waitForCommand(model)
    #expect(model.paused == nil && model.panel.selected == 80)
    #expect(hw.values[.upper] == 96 && hw.values[.lower] == 78)
    try await model.prepareToQuit()
    #expect(hw.values == initial)
}

@MainActor @Test func externalInactiveThresholdsEndTheTopUpInBothModels() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let hw = f.hardware
    let controller = Controller(hw)
    var client = PowerClient.simulated(hw)
    client.perform = { try controller.perform($0) }
    let model = f.launch(client: client)
    try await waitForCommand(model)
    model.apply(.fullOnce)
    try await waitForCommand(model)
    try #require(model.paused != nil)
    hw.values[.lower] = 60
    let external = hw.values
    try controller.monitor()
    model.refresh()
    #expect(!controller.needsMonitoring)
    #expect(model.paused == nil)
    #expect(!model.panel.limitLocked && model.panel.limit == 100)
    try await model.prepareToQuit()
    #expect(hw.values == external)
}

@MainActor @Test func topUpChecksBothThresholdsAfterAuthorization() async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    let hw = f.hardware
    var client = PowerClient.simulated(hw)
    let perform = client.perform
    client.perform = { command in
        hw.values[.lower] = 72
        return try await perform(command)
    }
    let model = f.launch(client: client)
    model.apply(.fullOnce)
    try await waitForCommand(model)
    #expect(model.actionError == ControlError.limitChanged.message)
    #expect(model.paused == nil && hw.writes.isEmpty)
    #expect(hw.values[.active] == 2 && hw.values[.lower] == 72)
}

@MainActor @Test func failedHoldAdjustmentWaitsForExplicitRetry() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let hw = f.hardware
    hw.level = 93
    let model = f.launch()
    try await waitForCommand(model)
    hw.level = 85
    hw.rejectOnce = .upper
    model.refresh()
    try await waitForCommand(model)
    #expect(model.actionError != nil && hw.values[.upper] == 93)
    let count = hw.writes.count
    model.refresh()
    #expect(!model.busy && hw.writes.count == count)
    model.refreshAll()
    try await waitForCommand(model)
    #expect(hw.values[.upper] == 85 && model.panel.selected == 80)
    try await model.prepareToQuit()
    #expect(hw.values[.active] == 0 && hw.values[.upper] == 80 && hw.values[.lower] == 78)
}

@MainActor @Test func failedHoldAfterTopUpCanBeRetriedWithoutAnotherSourceChange() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    let hw = f.hardware
    let model = f.launch()
    try await waitForCommand(model)
    model.apply(.fullOnce)
    try await waitForCommand(model)
    hw.level = 93
    hw.rejectOnce = .upper
    model.apply(.cancelFull)
    try await waitForCommand(model)
    try #require(model.actionError != nil && hw.values[.upper] == 80)
    let attempts = hw.writes.count
    model.refresh()
    #expect(!model.busy && hw.writes.count == attempts)
    model.refreshAll()
    try await waitForCommand(model)
    #expect(hw.values[.upper] == 93 && hw.values[.lower] == 78 && model.panel.limit == 80)
    #expect(model.preferences.savedLimit?.requestedLimit(matching: model.readings.current?.settings.thresholds) == 80)
    try await model.prepareToQuit()
}

@MainActor @Test func realFlowAndConnectionHaveIndependentLabels() throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    let hw = f.hardware
    hw.level = 91
    var client = PowerClient.simulated(hw)
    var battery = -8_700
    var input = 170
    client.inputs.telemetry = { PowerReading(updated: Date(), load: nil, batteryMW: battery, adapterMW: input) }
    let model = f.launch(client: client)
    #expect(model.readings.powerSourceTitle == expectedText("AC · 9 W drain", "Сеть · разряд 9 Вт"))
    #expect(model.chargeIndicator == .drainingOnAC)
    #expect(model.panel.canDischarge)
    input = 17_000
    model.refresh()
    #expect(model.readings.powerSourceTitle == expectedText("AC · 9 W drain", "Сеть · разряд 9 Вт"))
    #expect(model.readings.status == .drainingOnAC(milliwatts: 8_700))
    battery = -500
    model.refresh()
    #expect(model.readings.powerSourceTitle == expectedText("AC · <1 W drain", "Сеть · разряд <1 Вт"))
    battery = 0
    model.refresh()
    #expect(model.readings.powerSourceTitle == localized("Power Adapter"))
    #expect(model.chargeIndicator == .adapterPower)
    hw.online = false
    model.refresh()
    #expect(model.readings.powerSourceTitle == localized("Battery"))
    #expect(!model.panel.canDischarge)
    hw.online = true
    hw.charging = true
    model.refresh()
    #expect(model.readings.powerSourceTitle == localized("Power Adapter"))
    hw.sourceFollowsAdapter = false
    hw.values[.adapter] = 1
    model.refresh()
    #expect(model.readings.powerSourceTitle == localized("Battery"))
    #expect(model.readings.status == .discharging)
}

@MainActor @Test func quitDuringConfirmationDrainsTheCommandBeforeRestoring() async throws {
    let f = try LimitFixture()
    defer { f.cleanUp() }
    let initial = f.hardware.values
    var client = PowerClient.simulated(f.hardware)
    let perform = client.perform
    var commands: [Command] = []
    client.perform = { command in
        commands.append(command)
        await Task.yield()
        return try await perform(command)
    }
    let model = f.launch(client: client)
    model.choose(69)
    model.confirmLimit()
    model.resetDraft()
    #expect(model.pendingLimit == 69 && model.busy)
    try await model.prepareToQuit()
    #expect(commands.count == 2 && commands.last == .finish)
    #expect(f.hardware.values == initial)
    #expect(model.preferences.savedLimit?.target.upper == 69)
}

@MainActor @Test func failedRetryKeepsExitProtectionUntilAValidReading() async throws {
    let f = try LimitFixture(legacy: true)
    defer { f.cleanUp() }
    var client = PowerClient.simulated(f.hardware)
    let perform = client.perform
    var attempts = 0
    client.perform = { command in
        if case .limit = command {
            attempts += 1
            if attempts == 1 { throw ControlError.cancelled }
        }
        return try await perform(command)
    }
    let model = f.launch(client: client)
    try await waitForCommand(model)
    f.hardware.controllerError = .unavailable
    model.refreshAll()
    #expect(model.launchFailed && attempts == 1)
    f.hardware.controllerError = nil
    model.refresh()
    try await waitForCommand(model)
    #expect(!model.launchFailed && attempts == 2)
    try await model.prepareToQuit()
    #expect(f.hardware.values[.active] == 0)
}
