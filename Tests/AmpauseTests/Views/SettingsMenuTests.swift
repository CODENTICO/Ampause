import AppKit
import Synchronization
import Testing

@testable import Ampause

@Test func settingsShowInstalledVersionWithoutBuildNumber() throws {
    let app = AppMetadata.current
    let installed = try #require(app.version)
    #expect(app.title == "Ampause \(installed.number)")
    #expect(app.updatePublicKey?.count == 32)
    #expect(!AppResources.license.isEmpty)
    #expect(!app.isRunningBundle)
    let info = ["CFBundleShortVersionString": "2.0.0", "CFBundleVersion": "999"]
    #expect(AppMetadata(info: info).title == "Ampause 2.0.0")
    for bad in [nil, ["CFBundleVersion": "999"], ["CFBundleShortVersionString": "01.2.3"]] {
        let invalid = AppMetadata(info: bad)
        #expect(invalid.version == nil && invalid.title == "Ampause")
    }
}

@MainActor
func verifySettingsClicks(
    _ button: NSStatusBarButton, startup: AppDelegate, model: ChargeViewModel
) throws {
    let preferences = model.preferences
    let bar = try #require(button.window)
    let location = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
    func click(right: Bool = false, control: Bool = false) throws {
        func event(_ type: NSEvent.EventType) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: type, location: location, modifierFlags: control ? [.control] : [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: bar.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        }
        // NSButton tracks the release in its own event loop. Keep both events inside this test app.
        NSApp.postEvent(try event(right ? .rightMouseUp : .leftMouseUp), atStart: true)
        NSApp.sendEvent(try event(right ? .rightMouseDown : .leftMouseDown))
    }

    let menu = startup.settingsMenu
    let openings = Mutex(0)
    let observer = NotificationCenter.default.addObserver(
        forName: NSMenu.didBeginTrackingNotification, object: menu, queue: nil
    ) { _ in
        openings.withLock { $0 += 1 }
    }
    defer { NotificationCenter.default.removeObserver(observer) }
    let timer = Timer(timeInterval: 0.05, repeats: true) { _ in
        MainActor.assumeIsolated { startup.settingsMenu.cancelTrackingWithoutAnimation() }
    }
    RunLoop.main.add(timer, forMode: .eventTracking)
    defer {
        timer.invalidate()
        startup.panel.dismissPanel()
    }

    try click(right: true)
    #expect(openings.withLock { $0 } == 1)
    #expect(!startup.panel.isVisible)
    let version = AppMetadata.current.title
    let refreshTitle = expectedText("Refresh Readings", "Обновить показания")
    let settings = expectedText("Settings…", "Настройки…")
    let commands = menu.items.filter { !$0.isHidden && !$0.isSeparatorItem }
    #expect(
        commands.map(\.title) == [
            version, settings, refreshTitle, localized("Check for Updates…"), localized("Quit Ampause"),
        ])
    #expect(menu.item(withTitle: version)?.isEnabled == false)
    #expect(menu.item(withTitle: settings)?.keyEquivalent == ",")
    #expect(menu.item(withTitle: refreshTitle)?.keyEquivalent == "r")
    #expect(startup.settingsWindow == nil)
    menu.performActionForItem(at: try #require(menu.items.firstIndex { $0.title == settings }))
    let window = try #require(startup.settingsWindow)
    defer { window.close() }
    #expect(window.isVisible)
    #expect(!startup.panel.isVisible)
    window.navigation.select(.battery)
    window.close()
    #expect(!window.isVisible)
    #expect(model.menuBarState.indicator == .lowPower)
    preferences.colorIndicator = false
    #expect(model.menuBarState.indicator == .neutral)
    preferences.showRuntime = true
    try click(control: true)
    #expect(openings.withLock { $0 } == 2)
    #expect(!startup.panel.isVisible)
    try click()
    #expect(startup.panel.isVisible)
    let content = try #require(startup.panel.contentView)
    let dark = content.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    try verifyGaugeColor(panelBitmap(content, dark: dark), expected: .neutral)
    preferences.colorIndicator = true
    #expect(model.menuBarState.indicator == .lowPower)
    content.needsLayout = true
    try verifyGaugeColor(panelBitmap(content, dark: dark), expected: .lowPower)
    func command(_ key: String, code: UInt16, in target: NSWindow) throws -> Bool {
        let shortcut = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: 0, windowNumber: target.windowNumber, context: nil,
                characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
        return target.performKeyEquivalent(with: shortcut)
    }
    #expect(try command(",", code: 43, in: startup.panel))
    #expect(!startup.panel.isVisible)
    #expect(window.isVisible)
    #expect(window === startup.settingsWindow)
    #expect(window.navigation.page == .battery)
    let searchRequest = window.navigation.searchRequest
    #expect(try command("f", code: 3, in: window))
    #expect(window.navigation.searchRequest == searchRequest + 1)
    #expect(try command("[", code: 33, in: window))
    #expect(window.navigation.page == .general)
    #expect(try command("]", code: 30, in: window))
    #expect(window.navigation.page == .battery)
    #expect(try command("w", code: 13, in: window))
    #expect(!window.isVisible)
    try click(right: true)
    #expect(openings.withLock { $0 } == 3)
    #expect(!startup.panel.isVisible)
    let refresh = try #require(menu.items.firstIndex { $0.title == refreshTitle })
    menu.performActionForItem(at: refresh)
    #expect(startup.panel.isVisible)
    #expect(model.readings.refreshFeedback != nil)
    try click()
    #expect(!startup.panel.isVisible)
    #expect(model.readings.refreshFeedback == nil)
    #expect(openings.withLock { $0 } == 3)
}
