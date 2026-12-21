import AppKit
import SwiftUI
import Testing

@testable import Ampause
@testable import PowerKit

@MainActor private func spinner(in view: NSView) -> NSProgressIndicator? {
    if let indicator = view as? NSProgressIndicator { return indicator }
    for child in view.subviews {
        if let indicator = spinner(in: child) { return indicator }
    }
    return nil
}

@MainActor @Test(arguments: [90, 100])
func confirmingLimitKeepsSelectionWithoutSpinner(_ target: Int) async throws {
    _ = NSApplication.shared
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let model = ChargeViewModel(preferences: PreferencesViewModel(defaults: store), power: .simulated(TestHardware()))
    model.refresh()
    model.choose(target)
    let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
    let panel = NSHostingView(rootView: ChargePanel(model: model))
    window.contentView = panel
    let size = panel.fittingSize
    window.setContentSize(size)
    model.confirmLimit()
    model.resetDraft()
    #expect(model.busy && model.pendingLimit == target)
    #expect(model.panel.selected == target && model.panel.controls == .confirm(target))
    panel.needsLayout = true
    panel.layoutSubtreeIfNeeded()
    #expect(panel.fittingSize == size)
    #expect(spinner(in: panel) == nil)

    let settings = NSHostingView(
        rootView: VStack { BatterySettings(model: model, navigation: SettingsNavigation()) }.frame(width: 520))
    window.contentView = settings
    window.setContentSize(settings.fittingSize)
    settings.layoutSubtreeIfNeeded()
    #expect(spinner(in: settings) == nil)

    try await waitForCommand(model)
    #expect(model.panel.limit == target && model.pendingLimit == nil)
    #expect(model.readings.status == .starting)
    window.contentView = panel
    window.setContentSize(panel.fittingSize)
    panel.layoutSubtreeIfNeeded()
    #expect(spinner(in: panel) == nil)
}

@MainActor @Test(arguments: [false, true])
func runtimeIndicatorKeepsDetailsSize(dark: Bool) throws {
    _ = NSApplication.shared
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    var seconds: TimeInterval = -1
    var sample: LoadSample?
    client.inputs.timeRemaining = { seconds }
    client.inputs.telemetry = { sample.map { PowerReading(updated: $0.updated, load: $0, chargingMW: nil) } }
    let model = ChargeViewModel(testing: client)
    let readings = model.readings
    model.refresh()
    #expect(!readings.isCalculatingRuntime && readings.runtimeText == "—")

    let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let view = NSHostingView(
        rootView: ChargeDetails(readings: readings, showRuntime: true, modes: model.modes)
            .modifier(PanelSurface()))
    window.contentView = view
    let size = view.fittingSize
    window.setContentSize(size)
    func check(_ loading: Bool) {
        model.refresh()
        view.needsLayout = true
        view.layoutSubtreeIfNeeded()
        #expect(readings.isCalculatingRuntime == loading)
        #expect(view.fittingSize == size)
        let indicator = spinner(in: view)
        #expect((indicator != nil) == loading)
        if let indicator {
            #expect(indicator.isIndeterminate)
            #expect(indicator.style == .spinning)
        }
    }

    check(false)
    let now = Date()
    sample = LoadSample(
        remainingMAh: 4_000, voltageMV: 12_000, accumulatedLoad: 0, count: 0, updated: now.addingTimeInterval(-60))
    check(true)
    sample = LoadSample(remainingMAh: 4_000, voltageMV: 12_000, accumulatedLoad: 480_000, count: 60, updated: now)
    check(false)
    #expect(readings.runtime?.minutes == 360)
    sample = nil
    hw.online = false
    check(true)
    seconds = 7200
    check(false)
    #expect(readings.runtime?.minutes == 120)
}
