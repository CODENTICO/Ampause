import Foundation
import PowerKit
import Testing

@testable import Ampause

@MainActor
private func waitUntil(_ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(2))
    while !condition() && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(condition())
}

@MainActor @Test func batteryTimerUsesTheHelpersDeadline() async throws {
    let hw = TestHardware()
    let controller = Controller(hw, waitForAdapter: {})
    let now = Date(timeIntervalSinceReferenceDate: 700_000_000.125)
    var client = PowerClient.simulated(hw)
    client.perform = { try controller.perform($0, now: now) }
    let model = ChargeViewModel(testing: client)
    model.refresh()
    model.apply(.batteryHour)
    try await waitForCommand(model)
    #expect(model.resumeAt == now.addingTimeInterval(PowerPolicy.batteryHourSeconds))
    try controller.monitor(now: now.addingTimeInterval(PowerPolicy.batteryHourSeconds))
    model.refresh()
    #expect(model.resumeAt == nil && model.readings.onAdapter)
}

@MainActor @Test func wrongConfirmationNeverPersistsTheRequestedLimit() async throws {
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    let original = try PowerSettings(reading: hw).registers
    client.perform = { _ in PowerCommandResult(registers: original, adapterEnabled: true, temporary: nil) }
    let model = ChargeViewModel(testing: client)
    model.refresh()
    model.apply(.limit(65))
    try await waitForCommand(model)
    #expect(model.actionError == ControlError.verification.message)
    #expect(model.preferences.savedLimit == nil && model.panel.limit == 80)
    #expect(hw.writes.isEmpty)
}

@MainActor @Test func lateSnapshotCannotReplaceANewerSourceOrCommand() async throws {
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    let inputs = client.inputs
    var blocked: CheckedContinuation<Void, Never>?
    var delay = false
    var resumed = 0
    client.source = .background { pending in
        let snapshot = try inputs.read(pending: pending)
        if delay {
            delay = false
            await withCheckedContinuation { blocked = $0 }
            resumed += 1
        }
        return snapshot
    }
    let model = ChargeViewModel(testing: client)
    var updates = 0
    model.onRefresh = { updates += 1 }
    defer { blocked?.resume() }
    delay = true
    model.refresh(visible: true)
    try await waitUntil { blocked != nil }
    hw.online = false
    hw.level = 69
    model.refresh()
    try await waitUntil { updates == 1 }
    #expect(!model.readings.onAdapter && model.modes.groups.first?.id == .battery)
    await model.readings.health.waitForRefresh()
    #expect(model.readings.capacityText == "93%")
    blocked?.resume()
    blocked = nil
    try await waitUntil { resumed == 1 }
    #expect(updates == 1 && model.readings.current?.source.percent == 69)

    delay = true
    model.refresh()
    try await waitUntil { blocked != nil }
    model.apply(.limit(70))
    try await waitForCommand(model)
    blocked?.resume()
    blocked = nil
    try await waitUntil { resumed == 2 }
    #expect(updates == 2 && model.panel.limit == 70)
    #expect(model.readings.current?.settings.limit == 70)
    try await model.prepareToQuit()
}

@MainActor @Test func pendingAuthorizationChecksOnlyTheBatteryThenRefreshes() async throws {
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    var reads = 0
    client.inputs.settings = {
        reads += 1
        return try PowerSettings(reading: hw)
    }
    let inputs = client.inputs
    client.source = .background { try inputs.read(pending: $0) }
    var blocked: CheckedContinuation<Void, Never>?
    let perform = client.perform
    client.perform = { command in
        if case .limit = command { await withCheckedContinuation { blocked = $0 } }
        return try await perform(command)
    }
    defer { blocked?.resume() }
    let model = ChargeViewModel(testing: client)
    var updates = 0
    model.onRefresh = { updates += 1 }
    model.refresh()
    try await waitUntil { updates == 1 }
    model.choose(70)
    model.confirmLimit()
    try await waitUntil { blocked != nil }
    model.refresh()
    try await waitUntil { updates == 2 }
    #expect(reads == 1 && model.busy && model.pendingLimit == 70)
    hw.batteryError = .batteryMissing
    model.refresh()
    try await waitUntil { updates == 3 }
    #expect(model.readings.current == nil && reads == 1)
    hw.batteryError = nil
    blocked?.resume()
    blocked = nil
    try await waitForCommand(model)
    #expect(reads == 2 && model.pendingLimit == nil && model.panel.limit == 70)
    try await model.prepareToQuit()
}

@MainActor @Test func dismissedPanelDoesNotReopenRefreshFeedback() async throws {
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    let inputs = client.inputs
    client.source = .background { try inputs.read(pending: $0) }
    let model = ChargeViewModel(testing: client)
    model.refreshFromMenu()
    model.panelDismissed()
    try await waitUntil { model.readings.current != nil }
    await model.readings.health.waitForRefresh()
    #expect(model.readings.health.maximumCapacity == 93)
    #expect(model.readings.refreshFeedback == nil)
}

@MainActor @Test(arguments: [Command.batteryHour, .battery, .fullOnce])
func lostHelperClearsUnmonitoredModesAndRefreshes(command: Command) async throws {
    let hw = TestHardware()
    let client = PowerClient.simulated(hw)
    let model = ChargeViewModel(testing: client)
    var warnings = 0
    model.onInterruptedMode = { warnings += 1 }
    model.refresh()
    model.apply(command)
    try await waitForCommand(model)
    let writes = hw.writes
    hw.level = 69
    client.events.disconnected()
    #expect(warnings == 1 && model.actionError == ControlError.connection.message)
    #expect(model.resumeAt == nil && model.paused == nil)
    #expect(model.readings.current?.source.percent == 69)
    #expect(model.panel.controls == (command == .fullOnce ? .options : .restoreAdapter))
    model.refresh()
    #expect(hw.writes == writes)
}

@MainActor @Test func lostHelperKeepsTheLimitAndWaitsForExplicitRetry() async throws {
    let hw = TestHardware()
    hw.level = 95
    hw.values[.active] = 0
    let original = hw.values
    var client = PowerClient.simulated(hw)
    var controller = Controller(hw, waitForAdapter: {})
    var calls = 0
    client.perform = { command in
        calls += 1
        return try controller.perform(command)
    }
    let model = ChargeViewModel(testing: client)
    model.refresh()
    model.apply(.limit(80))
    try await waitForCommand(model)
    let saved = try #require(model.preferences.savedLimit)
    controller = Controller(hw, waitForAdapter: {})
    hw.level = 91
    client.events.disconnected()
    model.refresh()
    #expect(model.launchFailed && model.actionError == ControlError.connection.message)
    #expect(model.preferences.savedLimit == saved && model.panel.limit == 80)
    #expect(calls == 1 && !model.busy)
    model.refreshAll()
    try await waitForCommand(model)
    #expect(calls == 2 && model.actionError == nil && !model.launchFailed)
    try await model.prepareToQuit()
    #expect(hw.values == original)
}

@MainActor @Test func lateReplyCannotReinstateAnInterruptedTimer() async throws {
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    let events = client.events
    let perform = client.perform
    client.perform = { command in
        let result = try await perform(command)
        events.disconnected()
        return result
    }
    let model = ChargeViewModel(testing: client)
    model.refresh()
    model.apply(.batteryHour)
    try await waitForCommand(model)
    #expect(model.actionError == ControlError.connection.message)
    #expect(model.resumeAt == nil && model.panel.controls == .restoreAdapter)
}

@MainActor @Test func reconnectAloneDoesNotConfirmAdapterRecovery() async throws {
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    var controller = Controller(hw, waitForAdapter: {})
    client.perform = { try controller.perform($0) }
    let model = ChargeViewModel(testing: client)
    model.refresh()
    model.apply(.batteryHour)
    try await waitForCommand(model)
    controller = Controller(hw, waitForAdapter: {})
    client.events.disconnected()
    await #expect(throws: ControlError.connection) { try await model.prepareToQuit() }
    #expect(model.panel.controls == .restoreAdapter)
    model.apply(.mains)
    try await waitForCommand(model)
    try await model.prepareToQuit()
    #expect(hw.values[.adapter] == 0)
}
