import AppKit
import SwiftUI
import Testing

@testable import Ampause
@testable import PowerKit

@MainActor @Test(arguments: [false, true])
func runtimeIndicatorKeepsDetailsSize(dark: Bool) throws {
    _ = NSApplication.shared
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    var seconds: TimeInterval = -1
    var sample: LoadSample?
    client.timeRemaining = { seconds }
    client.telemetry = { sample.map { PowerReading(updated: $0.updated, load: $0, chargingMW: nil) } }
    let model = ChargeViewModel(power: client)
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
    func spinner(in view: NSView) -> NSProgressIndicator? {
        if let indicator = view as? NSProgressIndicator { return indicator }
        for child in view.subviews {
            if let indicator = spinner(in: child) { return indicator }
        }
        return nil
    }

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
