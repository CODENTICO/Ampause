import AppKit
import Testing

@testable import Ampause

@MainActor
func openPanelMenu(in view: NSView, title: String) throws -> NSMenu {
    func findButton(_ view: NSView) -> NSPopUpButton? {
        if let button = view as? NSPopUpButton, button.title == title { return button }
        for subview in view.subviews {
            if let button = findButton(subview) { return button }
        }
        return nil
    }
    let button = try #require(findButton(view))
    // SwiftUI builds the native menu when the button is opened.
    let timer = Timer(timeInterval: 0.05, repeats: true) { _ in
        MainActor.assumeIsolated { button.menu?.cancelTrackingWithoutAnimation() }
    }
    RunLoop.main.add(timer, forMode: .eventTracking)
    defer { timer.invalidate() }
    button.performClick(nil)
    return try #require(button.menu)
}

@MainActor
func verifyEnergyModeCheckmarks(in content: NSView, modes: EnergyModeViewModel) throws {
    let popup = try openPanelMenu(in: content, title: modes.currentTitle)
    #expect(popup.showsStateColumn)
    let checked = popup.items.filter { $0.state == .on }
    #expect(checked.map(\.title) == modes.groups.map(\.selected.title))
}
