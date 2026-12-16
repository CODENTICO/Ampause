import AppKit
import Testing

@testable import Ampause

@Test func waitForRealMenuBarPosition() throws {
    let display = CGRect(x: 0, y: 0, width: 1800, height: 1169)
    let visible = CGRect(x: 0, y: 64, width: 1800, height: 1061)
    let placeholder = CGRect(x: 0, y: -35, width: 72.5, height: 27)
    #expect(PanelAnchor(button: placeholder, screen: display, visibleFrame: visible, width: 326) == nil)
    #expect(PanelAnchor(button: .zero, screen: display, visibleFrame: visible, width: 326) == nil)
    let button = CGRect(x: 1198, y: 1134, width: 72.5, height: 27)
    let anchor = try #require(PanelAnchor(button: button, screen: display, visibleFrame: visible, width: 326))
    let frame = anchor.frame(width: 326, height: 310)
    #expect(abs(frame.midX - button.midX) <= 0.5)
    #expect(frame.maxY == visible.maxY - 5)
}

@Test func topEdgeIsFixedAcrossResizes() throws {
    let display = CGRect(x: -1440, y: 120, width: 1440, height: 900)
    let anchor = try #require(
        PanelAnchor(
            button: CGRect(x: -86, y: 995, width: 66, height: 25),
            screen: display, visibleFrame: display, width: 326))
    for height: CGFloat in [326.0, 462.5, 326, 302.25, 326] {
        let bounds = anchor.frame(width: 326, height: height)
        #expect(bounds.maxY == 990)
        #expect(bounds.maxX == -6)
        #expect(bounds.minY == CGFloat(990) - height.rounded(.up))
    }
}
