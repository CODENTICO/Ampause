import Foundation
import Testing

@testable import Ampause
@testable import PowerKit

@MainActor private func waitForMode(_ model: EnergyModeViewModel) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(2))
    while model.isApplying && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(!model.isApplying)
}

@MainActor @Test func modeMenuTracksSystemChangesAndAvailability() throws {
    let hw = TestHardware()
    hw.modes[.adapter] = EnergyProfile(selected: .high, supportsLow: true, supportsHigh: true)
    let model = ChargeViewModel(testing: .simulated(hw))
    model.refresh()
    let modes = model.modes
    #expect(modes.currentTitle == expectedText("High Power", "Высокая мощность"))
    #expect(modes.groups.map(\.id) == [.adapter, .battery])
    #expect(modes.groups.map(\.choices.count) == [3, 2])
    #expect(modes.groups.map(\.selected.mode) == [.high, .low])
    #expect(modes.groups.allSatisfy { $0.choices.contains($0.selected) })
    let originalHigh = try #require(modes.groups[0].choices.last)

    hw.modes[.adapter] = EnergyProfile(selected: .automatic, supportsLow: true, supportsHigh: false)
    model.refresh()
    #expect(modes.currentTitle == expectedText("Automatic", "Автоматически"))
    modes.select(originalHigh)
    #expect(!modes.isApplying)
    hw.online = false
    model.refresh()
    #expect(modes.currentTitle == expectedText("Low Power", "Энергосбережение"))
    #expect(modes.groups.map(\.id) == [.battery, .adapter])
    hw.modes = [:]
    model.refresh()
    #expect(modes.groups.isEmpty && model.readings.current != nil)
    #expect(model.panel.limit == 80)
    hw.batteryError = .batteryMissing
    model.refresh()
    #expect(modes.groups.isEmpty && modes.currentTitle == "—")
    #expect(hw.modeWrites.isEmpty)
}

@MainActor @Test func boltFollowsOnlyTheActiveEnergyProfile() async throws {
    let hw = TestHardware()
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let model = ChargeViewModel(preferences: PreferencesViewModel(defaults: store), power: .simulated(hw))
    model.preferences.showPercentage = false
    model.refresh()
    #expect(model.menuBarState.visibleLevel == nil)
    #expect(model.menuBarState.indicator == .neutral)
    let modes = model.modes
    var updates: [ChargeIndicator] = []
    modes.onSelectionChange = { [weak model] in
        if let model { updates.append(model.menuBarState.indicator) }
    }
    modes.select(try #require(modes.groups[0].choices.last))
    try await waitForMode(modes)
    #expect(updates == [.lowPower])
    modes.select(try #require(modes.groups[1].choices.first))
    try await waitForMode(modes)
    #expect(updates == [.lowPower, .lowPower])
    hw.online = false
    model.refresh()
    #expect(model.menuBarState.indicator == .neutral)
    #expect(hw.writes.isEmpty)
}

@MainActor @Test func inactiveProfileCanChangeWithoutLosingTheDraft() async throws {
    let hw = TestHardware()
    let model = ChargeViewModel(testing: .simulated(hw))
    model.refresh()
    model.choose(75)
    let modes = model.modes
    let choice = try #require(modes.groups.last?.choices.first)
    modes.select(choice)
    modes.select(choice)
    model.confirmLimit()
    #expect(modes.isApplying && !model.busy)
    try await waitForMode(modes)
    #expect(hw.modeWrites == [EnergyModeChange(source: .battery, mode: .automatic)])
    #expect(modes.errorMessage == nil)
    #expect(modes.currentTitle == EnergyMode.automatic.title)
    #expect(modes.groups.map(\.selected.mode) == [.automatic, .automatic])
    #expect(modes.groups.map(\.selected.source) == [.adapter, .battery])
    #expect(model.draft == 75 && hw.writes.isEmpty)
    modes.select(choice)
    #expect(!modes.isApplying)
}

@MainActor @Test func selectionKeepsItsSourceWhenCableChanges() async throws {
    let hw = TestHardware()
    let model = ChargeViewModel(testing: .simulated(hw))
    model.refresh()
    let modes = model.modes
    let change = try #require(modes.groups.first?.choices.last)
    modes.select(change)
    hw.online = false
    model.refresh()
    try await waitForMode(modes)
    #expect(hw.modeWrites == [EnergyModeChange(source: .adapter, mode: .low)])
    #expect(modes.groups.first?.id == .battery)
    #expect(modes.groups.map(\.selected.mode) == [.low, .low])
    #expect(modes.errorMessage == nil)
}

@MainActor @Test func modeFailuresKeepTheSystemValueAndTemporaryCharge() async throws {
    for cancel in [false, true] {
        let hw = TestHardware()
        var client = PowerClient.simulated(hw)
        client.modes.set = { _ in
            if cancel { throw ControlError.cancelled }
        }
        let model = ChargeViewModel(testing: client)
        model.refresh()
        model.apply(.fullOnce)
        try await waitForCommand(model)
        let modes = model.modes
        let change = try #require(modes.groups.first?.choices.last)
        modes.select(change)
        try await waitForMode(modes)
        #expect(modes.currentTitle == EnergyMode.automatic.title)
        #expect(modes.groups.map(\.selected.mode) == [.automatic, .low])
        let expected = cancel ? ControlError.cancelled : .modeUnconfirmed
        #expect(modes.errorMessage == expected.message)
        #expect(model.panel.controls == .restoreLimit)
    }
}

@MainActor @Test func modeFollowsForcedBatteryAndAdapterRestoration() async throws {
    let hw = TestHardware()
    let model = ChargeViewModel(testing: .simulated(hw))
    model.refresh()
    let adapterChoice = try #require(model.modes.groups.first?.choices.last)
    model.apply(.batteryHour)
    model.modes.select(adapterChoice)
    #expect(!model.modes.isApplying)
    try await waitForCommand(model)
    #expect(hw.online && !model.readings.onAdapter)
    #expect(model.modes.currentTitle == EnergyMode.low.title)
    #expect(model.modes.groups.first?.id == .battery)
    let deadline = model.resumeAt
    let choice = try #require(model.modes.groups.first?.choices.first)
    model.modes.select(choice)
    try await waitForMode(model.modes)
    #expect(model.modes.currentTitle == EnergyMode.automatic.title)
    #expect(model.resumeAt == deadline && model.panel.controls == .restoreAdapter)
    #expect(hw.modeWrites == [EnergyModeChange(source: .battery, mode: .automatic)])
    model.apply(.mains)
    try await waitForCommand(model)
    #expect(model.modes.groups.first?.id == .adapter)
    #expect(model.panel.limit == 80)
}
