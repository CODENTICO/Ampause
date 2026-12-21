import AppKit

@MainActor
final class MenuBarButton {
    private let button: NSStatusBarButton
    private let bolt: MenuBarBoltView
    private var displayed: MenuBarState?

    init(_ button: NSStatusBarButton) {
        self.button = button
        button.title = ""
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        button.setAccessibilityLabel("Ampause")
        bolt = MenuBarBoltView(frame: button.bounds)
        bolt.autoresizingMask = [.width, .height]
        bolt.setAccessibilityElement(false)
        button.addSubview(bolt)
    }

    func showSettings(_ menu: NSMenu) {
        // Keep the status item's primary action available after the menu closes.
        button.highlight(true)
        defer { button.highlight(false) }
        let bottom = button.isFlipped ? button.bounds.maxY : button.bounds.minY
        menu.appearance = NSApp.appearance
        menu.popUp(positioning: nil, at: NSPoint(x: button.bounds.minX, y: bottom), in: button)
    }

    func display(_ state: MenuBarState) {
        let value = state.accessibilityValue
        let tooltip = value.map { "Ampause — \($0)" } ?? "Ampause"
        guard displayed != state || button.toolTip != tooltip else { return }
        button.toolTip = tooltip
        button.setAccessibilityValue(value)

        if displayed?.visibleLevel != state.visibleLevel || displayed?.usesTemplateBolt != state.usesTemplateBolt {
            button.image = MenuBarIcon.image(percentage: state.visibleLevel, includeBolt: state.usesTemplateBolt)
        }
        bolt.indicator = state.indicator
        displayed = state
    }
}
