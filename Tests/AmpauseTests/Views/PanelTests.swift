import AppKit
import SwiftUI
import Testing

@testable import Ampause
@testable import PowerKit

// Screen captures can carry the display's hardware profile.
private func snapshotPNG(_ bitmap: NSBitmapImageRep) throws -> Data {
    let standard = try #require(bitmap.converting(to: .sRGB, renderingIntent: .default))
    return try #require(standard.representation(using: .png, properties: [:]))
}

@MainActor @Test func panelLayout() async throws {
    _ = NSApplication.shared
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
    let cases = [
        "default", "forecast", "estimating", "charging", "switch", "cell", "draft", "full", "unplugged",
        "starting", "slider-starting", "once", "restored", "error", "missing", "low", "half", "discharged", "high",
        "no-modes", "full-limited", "mono-charging", "mono-saving", "mono-low", "hold", "ac-drain", "plugged-in",
    ]
    for name in cases {
        for dark in [false, true] {
            let hw = TestHardware()
            hw.level =
                [
                    "charging": 86, "full": 100, "full-limited": 100, "cell": 55, "low": 15,
                    "starting": 82, "once": 82, "restored": 83, "half": 50, "discharged": 9, "mono-charging": 73,
                    "forecast": 83,
                    "mono-low": 15, "mono-saving": 62,
                    "hold": 94, "ac-drain": 95, "plugged-in": 56,
                ][name] ?? 80
            hw.values[.adapter] = name == "cell" ? 1 : 0
            hw.values[.active] = ["full", "charging"].contains(name) ? 0 : 2
            hw.online = !["cell", "unplugged", "discharged", "mono-saving", "mono-low", "estimating"].contains(name)
            if name == "missing" { hw.batteryError = .batteryMissing }
            if name == "error" { hw.controllerError = .unavailable }
            if name == "high" {
                hw.modes[.adapter] = EnergyProfile(selected: .high, supportsLow: true, supportsHigh: true)
            }
            if name == "forecast" {
                hw.modes[.adapter] = EnergyProfile(selected: .low, supportsLow: true, supportsHigh: false)
            }
            if name == "no-modes" { hw.modes = [:] }
            var client = PowerClient.simulated(hw)
            client.inputs.battery = {
                if let failure = hw.batteryError { throw failure }
                return Battery(
                    percent: hw.level, onAC: hw.online,
                    charging: ["charging", "once", "low", "half", "restored", "mono-charging", "plugged-in"].contains(
                        name))
            }
            client.inputs.timeRemaining = { name == "estimating" ? -1 : 265 * 60 }
            client.inputs.telemetry = {
                if name == "hold" { return PowerReading(updated: Date(), load: nil, batteryMW: 0, adapterMW: 11_910) }
                if name == "ac-drain" {
                    return PowerReading(updated: Date(), load: nil, batteryMW: -11_540, adapterMW: 14_220)
                }
                if name == "plugged-in" {
                    return PowerReading(
                        updated: Date().addingTimeInterval(-15), load: nil, batteryMW: -17_966, adapterMW: 919)
                }
                return PowerReading(updated: Date(), load: nil, chargingMW: name.hasSuffix("starting") ? nil : 44_954)
            }
            let model = ChargeViewModel(preferences: PreferencesViewModel(defaults: store), power: client)
            model.preferences.colorIndicator = !name.hasPrefix("mono-")
            model.preferences.showRuntime = ["forecast", "cell", "high", "estimating"].contains(name)
            model.refreshAll()
            if name == "plugged-in" {
                #expect(model.readings.powerSourceTitle == expectedText("Power Adapter", "Сеть"))
                #expect(model.readings.status == .charging(milliwatts: nil))
            }
            if name == "hold" {
                model.apply(.limit(80))
                try await waitForCommand(model)
                #expect(model.readings.status == .adapterPower)
                #expect(model.panel.limit == 80)
            }
            if name == "switch" { model.toggleDischargeOptions() }
            if name == "draft" { model.choose(77) }
            if name == "once" || name == "starting" {
                model.apply(.fullOnce)
                try await waitForCommand(model)
                #expect(model.panel.controls == .restoreLimit)
            }
            if name == "slider-starting" {
                model.choose(81)
                model.confirmLimit()
                try await waitForCommand(model)
                #expect(model.readings.status == .starting)
            }
            if model.readings.current != nil {
                await model.readings.health.waitForRefresh()
                #expect(model.readings.health.maximumCapacity == 93)
            }
            model.preferences.theme = dark ? .dark : .light
            window.appearance = model.preferences.theme.appearance
            let view = NSHostingView(rootView: ChargePanel(model: model))
            window.contentView = view
            let size = view.fittingSize
            window.setContentSize(size)
            view.layoutSubtreeIfNeeded()
            #expect(size.width == 326)
            #expect(size.height < 500)
            let bitmap = try panelBitmap(view, dark: dark)
            if model.readings.current != nil {
                try verifyGaugeColor(bitmap, expected: model.menuBarState.indicator)
            }
            let png = try snapshotPNG(bitmap)
            let filename = "\(interfaceLanguage)-\(name)\(dark ? "-dark" : "").png"
            try png.write(to: URL(fileURLWithPath: ".build/\(filename)"))
        }
    }
}

// Opt in for an integration check with WindowServer. Regular test runs never
// add a menu item or bring a window to the front.
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["AMPAUSE_TEST_WINDOW"] == "1"))
func livePanelResize() async throws {
    let app = NSApplication.shared
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let hw = TestHardware()
    let preferences = PreferencesViewModel(defaults: store)
    let model = ChargeViewModel(preferences: preferences, power: .simulated(hw))
    model.refreshAll()

    let originalAppearance = app.appearance
    defer { app.appearance = originalAppearance }
    let startupModel = ChargeViewModel(preferences: preferences, power: .simulated(hw))
    #expect(preferences.theme == .dark)
    let startup = AppDelegate(model: startupModel, family: .notebook)
    let login = NSAppleEventDescriptor(
        eventClass: kCoreEventClass, eventID: kAEOpenApplication,
        targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
        transactionID: AETransactionID(kAnyTransactionID))
    login.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
    startup.launch(event: login)
    let item = startup.item
    let panel = PanelWindow(model: model)
    defer {
        panel.dismissPanel()
        startup.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        NSStatusBar.system.removeStatusItem(item)
    }
    #expect(!startup.panel.isVisible)
    let button = try #require(item.button)
    #expect(app.appearance?.name == .darkAqua)
    try verifyMenuBarButton(button, startup: startup, preferences: preferences, hw: hw)
    #expect(app.appearance?.name == .darkAqua)
    // Request presentation immediately, even when the status item still
    // has its temporary offscreen coordinates.
    panel.present(under: button)
    if let window = button.window, let display = window.screen, !window.frame.intersects(display.frame) {
        #expect(!panel.isVisible)
    }
    // The test runner doesn't run NSApplication's event loop.
    for _ in 0..<100 {
        while let event = app.nextEvent(matching: .any, until: Date(), inMode: .default, dequeue: true) {
            app.sendEvent(event)
        }
        if panel.isVisible { break }
        try await Task.sleep(for: .milliseconds(20))
    }
    try await Task.sleep(for: .milliseconds(200))
    let bar = try #require(button.window)
    let screen = try #require(bar.screen)
    let icon = bar.convertToScreen(button.convert(button.bounds, to: nil))
    let start = panel.frame
    // Login must stay silent even after the icon has its final coordinates.
    #expect(!startup.panel.isVisible)
    try #require(panel.isVisible)
    let expectedX = min(
        max(icon.midX, screen.visibleFrame.minX + 6 + start.width / 2),
        screen.visibleFrame.maxX - 6 - start.width / 2)
    #expect(abs(start.midX - expectedX) <= 0.5)
    #expect(start.maxY < icon.minY)
    let panelContent = NSHostingView(rootView: ChargePanel(model: model))
    #expect(start.height == ceil(panelContent.fittingSize.height))
    #expect(start.maxY < screen.frame.maxY)
    #expect(screen.frame.contains(start))
    #expect(button.bounds.width >= 48)
    let image = try #require(button.image)
    #expect(image.size.height <= button.bounds.height)
    let initialWidth = button.bounds.width
    for visible in [false, true] {
        preferences.showPercentage = visible
        try await Task.sleep(for: .milliseconds(200))
        let visibleImage = try #require(button.image)
        #expect(visibleImage.size.width <= button.bounds.width)
        #expect(visible ? button.bounds.width == initialWidth : button.bounds.width < initialWidth)
        #expect(panel.frame.maxY == start.maxY)
        let snapshot = try #require(button.bitmapImageRepForCachingDisplay(in: button.bounds))
        button.cacheDisplay(in: button.bounds, to: snapshot)
        let data = try snapshotPNG(snapshot)
        try data.write(to: URL(fileURLWithPath: ".build/button-\(visible).png"))
        try verifyBoltColors(button, startup: startup, preferences: preferences, hw: hw)
    }
    #expect(panel.frame == start)
    let restoredImage = try #require(button.image)
    let estimate = model.readings.runtime
    #expect(!model.preferences.showRuntime)
    for visible in [true, false] {
        model.preferences.showRuntime = visible
        try await Task.sleep(for: .milliseconds(150))
        #expect(panel.frame.maxY == start.maxY)
        #expect(panel.frame.minX == start.minX)
        #expect(model.readings.runtime == estimate)
        if visible {
            #expect(panel.frame.height > start.height)
        } else {
            #expect(panel.frame == start)
        }
    }
    try await verifyDischargeDisclosure(panel, model: model, screen: screen)
    model.choose(90)
    try await Task.sleep(for: .milliseconds(150))
    #expect(panel.frame.maxY == start.maxY)
    #expect(panel.frame.minX == start.minX)
    #expect(panel.frame.height < start.height)
    let editingFrame = panel.frame
    let content = try #require(panel.contentView)
    for theme in [DisplayTheme.light, .dark, .system] {
        preferences.theme = theme
        try await Task.sleep(for: .milliseconds(150))
        #expect(app.appearance?.name == theme.appearance?.name)
        let expected = theme.appearance ?? app.effectiveAppearance
        let dark = expected.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        _ = try panelBitmap(content, dark: dark)
        #expect(panel.isVisible)
        #expect(!startup.panel.isVisible)
        #expect(button.image === restoredImage)
        #expect(button.toolTip == "Ampause — 80%")
        #expect(panel.frame == editingFrame)
        #expect(model.draft == 90)
        #expect(hw.writes.isEmpty)
    }
    panel.dismissPanel()
    #expect(!panel.isVisible)
    panel.present(under: button)
    #expect(panel.isVisible)
    #expect(panel.frame.maxY == start.maxY)
    #expect(panel.frame.minX == start.minX)
    try verifyEnergyModeCheckmarks(in: content, modes: model.modes)
    panel.dismissPanel()
    hw.online = false
    startup.powerChanged()
    try await verifyDeferredPresentation(under: button)
    try await verifyPollingWhenNavigating(under: button)
    // Run the synchronous click checks last. AppKit's nested menu loop
    // can stop the test runner before another async window check resumes.
    try verifySettingsClicks(button, startup: startup, model: startupModel)
    try verifySettingsDisclosures()
}

@MainActor
private func verifyDeferredPresentation(under button: NSStatusBarButton) async throws {
    for cancel in [true, false] {
        let hw = TestHardware()
        var client = PowerClient.simulated(hw)
        let inputs = client.inputs
        client.source = .background { try inputs.read(pending: $0) }
        let model = ChargeViewModel(testing: client)
        let windows = WindowCoordinator(model: model)
        windows.attach(to: button)
        model.onRefresh = { [weak windows] in windows?.readingsChanged() }
        defer {
            windows.dismissPanel()
            windows.stop()
        }
        windows.start(atLogin: false)
        #expect(windows.showingPanel && !windows.panel.isVisible)
        if cancel { windows.dismissPanel() }
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while model.readings.current == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(model.readings.current != nil)
        #expect(windows.panel.isVisible == !cancel)
        #expect(hw.writes.isEmpty)
    }
}

@MainActor
private func verifyPollingWhenNavigating(under button: NSStatusBarButton) async throws {
    let hw = TestHardware()
    let client = PowerClient.simulated(hw)
    let model = ChargeViewModel(testing: client)
    let events = PowerEvents()
    let windows = WindowCoordinator(model: model, events: events)
    windows.attach(to: button)
    windows.start(atLogin: true)
    defer {
        windows.settingsWindow?.close()
        windows.dismissPanel()
        windows.stop()
    }
    #expect(events.pollingInterval == .seconds(60))
    model.openSettings?()
    let window = try #require(windows.settingsWindow)
    for page in [SettingsPage.general, .statistics, .about, .history, .help] {
        window.navigation.select(page)
        #expect(events.pollingInterval == .seconds(60))
    }
    hw.level = 69
    window.navigation.select(.menuBar)
    #expect(model.readings.current?.source.percent == 69)
    #expect(events.pollingInterval == .seconds(4))
    window.navigation.select(.energy)
    windows.powerChanged()
    await model.readings.health.waitForRefresh()
    #expect(events.pollingInterval == .seconds(4))
    #expect(model.readings.health.maximumCapacity == nil)
    window.navigation.select(.battery)
    await model.readings.health.waitForRefresh()
    #expect(model.readings.health.maximumCapacity == 93)
    window.navigation.select(.help)
    #expect(events.pollingInterval == .seconds(60))
    window.navigation.back()
    #expect(events.pollingInterval == .seconds(4))
    window.windowDidMiniaturize(Notification(name: NSWindow.didMiniaturizeNotification))
    #expect(events.pollingInterval == .seconds(60))
    window.windowDidDeminiaturize(Notification(name: NSWindow.didDeminiaturizeNotification))
    #expect(events.pollingInterval == .seconds(4))
    window.close()
    #expect(events.pollingInterval == .seconds(60))
    windows.show()
    #expect(events.pollingInterval == .seconds(4))
    windows.panel.dismissPanel()
    #expect(events.pollingInterval == .seconds(60))
    model.apply(.batteryHour)
    try await waitForCommand(model)
    client.events.disconnected()
    #expect(windows.showingPanel && model.actionError != nil)
    #expect(events.pollingInterval == .seconds(4))
}
