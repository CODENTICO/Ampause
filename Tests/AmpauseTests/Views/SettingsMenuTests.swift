import AppKit
import Synchronization
import Testing

@testable import Ampause

@MainActor
func verifySettingsClicks(
    _ button: NSStatusBarButton, startup: AppDelegate, model: ChargeViewModel, panelMenu: NSMenu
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
    try compareMenu(menu, with: panelMenu)
    let discharge = localized("Discharge to Charge Limit")
    let dischargeIndex = try #require(menu.items.firstIndex { $0.title == discharge })
    #expect(menu.items[dischargeIndex].state == .off)
    menu.performActionForItem(at: dischargeIndex)
    #expect(preferences.dischargeToLimit)
    model.setDischargeToLimit(false)
    let limit = localized("Keep Charge Limit on Quit")
    let limitIndex = try #require(menu.items.firstIndex { $0.title == limit })
    #expect(menu.items[limitIndex].state == .off)
    menu.performActionForItem(at: limitIndex)
    #expect(preferences.keepLimitOnQuit)
    #expect(model.menuBarState.indicator == .lowPower)
    let color = localized("Show Charge Indicator in Color")
    let index = try #require(menu.items.firstIndex { $0.title == color })
    #expect(menu.items[index].state == .on)
    menu.performActionForItem(at: index)
    #expect(!preferences.colorIndicator)
    #expect(model.menuBarState.indicator == .neutral)
    preferences.showRuntime = true
    try click(control: true)
    #expect(openings.withLock { $0 } == 2)
    #expect(!startup.panel.isVisible)
    #expect(menu.item(withTitle: color)?.state == .off)
    #expect(menu.item(withTitle: localized("Show Time Remaining"))?.state == .on)

    try click()
    #expect(startup.panel.isVisible)
    let content = try #require(startup.panel.contentView)
    let dark = content.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    try verifyGaugeColor(panelBitmap(content, dark: dark), expected: .neutral)
    let reopened = try openPanelMenu(in: content, title: "")
    #expect(reopened.item(withTitle: color)?.state == .off)
    let toggle = try #require(reopened.items.firstIndex { $0.title == color })
    reopened.performActionForItem(at: toggle)
    #expect(preferences.colorIndicator)
    #expect(model.menuBarState.indicator == .lowPower)
    content.needsLayout = true
    try verifyGaugeColor(panelBitmap(content, dark: dark), expected: .lowPower)
    try click(right: true)
    #expect(menu.item(withTitle: color)?.state == .on)
    #expect(openings.withLock { $0 } == 3)
    #expect(!startup.panel.isVisible)
    try click()
    #expect(startup.panel.isVisible)
    try click()
    #expect(!startup.panel.isVisible)
    #expect(openings.withLock { $0 } == 3)
}

@MainActor
private func compareMenu(_ menu: NSMenu, with reference: NSMenu) throws {
    let items = menu.items.filter { !$0.isHidden }
    let expected = reference.items.filter { !$0.isHidden }
    try #require(!items.isEmpty && items.count == expected.count)
    for (item, other) in zip(items, expected) {
        #expect(item.title == other.title)
        #expect(item.isSeparatorItem == other.isSeparatorItem)
        #expect(item.state == other.state)
        #expect(item.keyEquivalent == other.keyEquivalent)
        #expect(item.hasSubmenu == other.hasSubmenu)
        if let submenu = item.submenu, let otherSubmenu = other.submenu {
            try compareMenu(submenu, with: otherSubmenu)
        }
    }
}
