import AppKit
import Testing

@testable import Ampause

@MainActor
func verifyDischargeDisclosure(_ panel: PanelWindow, model: ChargeViewModel, screen: NSScreen) async throws {
    let view = try #require(panel.contentView)
    let start = panel.frame
    let initial = try panelBitmap(view, dark: true)
    let scale = CGFloat(initial.pixelsWide) / view.bounds.width
    // The collapsed panel ends with two 32 pt actions and a 9 pt bottom inset.
    let rowCenter = start.height - 9 - 32 - 16
    let header = headerSamples(initial, scale: scale)
    let original = try chevronBounds(initial, scale: scale, rowCenter: rowCenter)
    #expect(original.height > original.width)

    for expanded in [true, false, true, false] {
        model.toggleDischargeOptions()
        // Check the first layout before yielding to the next run loop iteration.
        view.needsLayout = true
        view.layoutSubtreeIfNeeded()
        let frame = panel.frame
        #expect(expanded ? frame.height > start.height : frame == start)
        #expect(frame.maxY == start.maxY)
        #expect(frame.minX == start.minX)
        #expect(screen.frame.contains(frame))

        for sample in 0...12 {
            if sample > 0 { try await Task.sleep(for: .milliseconds(12)) }
            #expect(panel.isVisible)
            #expect(panel.frame == frame)
            guard [0, 1, 4, 12].contains(sample) else { continue }
            let image = try panelBitmap(view, dark: true)
            let arrow = try chevronBounds(image, scale: scale, rowCenter: rowCenter)
            #expect(abs(arrow.midY - original.midY) <= 1)
            #expect(abs(arrow.midX - original.midX) <= 1)
            #expect(expanded ? arrow.width > arrow.height : arrow.height > arrow.width)
            let unchanged = headerSamples(image, scale: scale) == header
            #expect(unchanged)
        }
    }
}

// Sample the battery and percentage, excluding the settings button's hover state.
@MainActor
private func headerSamples(_ image: NSBitmapImageRep, scale: CGFloat) -> [NSColor?] {
    stride(from: 4, to: 54, by: 4).flatMap { y in
        stride(from: 4, to: 180, by: 4).map { x in
            image.colorAt(x: Int(CGFloat(x) * scale), y: Int(CGFloat(y) * scale))
        }
    }
}

// Read the rendered symbol, since the window frame alone cannot detect a moving overlay.
@MainActor
private func chevronBounds(_ image: NSBitmapImageRep, scale: CGFloat, rowCenter: CGFloat) throws -> CGRect {
    let x = image.pixelsWide - Int(23 * scale)
    let y = Int(rowCenter * scale)
    let radius = Int(10 * scale)
    var bounds = CGRect.null
    for i in (x - radius)...(x + radius) {
        for j in (y - radius)...(y + radius) {
            guard let color = image.colorAt(x: i, y: j)?.usingColorSpace(.sRGB),
                color.brightnessComponent > 0.45
            else { continue }
            bounds = bounds.union(CGRect(x: i, y: j, width: 1, height: 1))
        }
    }
    try #require(!bounds.isNull, "The disclosure chevron left its row")
    return bounds.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
}
