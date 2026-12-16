import AppKit
import Testing

@testable import Ampause

@MainActor
private func render(_ icon: NSImage, scale: Int) throws -> NSBitmapImageRep {
    let bitmap = try #require(
        NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(icon.size.width) * scale, pixelsHigh: Int(icon.size.height) * scale,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0))
    bitmap.size = icon.size
    let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    icon.draw(in: CGRect(origin: .zero, size: icon.size))
    return bitmap
}

@MainActor @Test(arguments: [1, 2])
func menuBarMarkAndPercentage(scale: Int) throws {
    _ = NSApplication.shared
    let mark = MenuBarIcon.image(percentage: nil)
    #expect(mark.isTemplate)
    #expect(mark.size.width == mark.size.height)
    #expect(mark.size.height <= 18)
    let symbol = try render(mark, scale: scale)
    let side = symbol.pixelsWide
    let mid = side / 2
    #expect(symbol.colorAt(x: 0, y: 0)?.alphaComponent == 0)
    #expect(symbol.colorAt(x: mid, y: scale)?.alphaComponent == 0)
    #expect(symbol.colorAt(x: mid, y: mid)?.alphaComponent ?? 0 > 0.8)
    #expect(symbol.colorAt(x: scale, y: mid)?.alphaComponent ?? 0 > 0.5)
    let ring = try render(MenuBarIcon.image(percentage: nil, includeBolt: false), scale: scale)
    #expect(ring.colorAt(x: mid, y: mid)?.alphaComponent == 0)
    #expect(ring.colorAt(x: scale, y: mid)?.alphaComponent == symbol.colorAt(x: scale, y: mid)?.alphaComponent)
    let regular = MenuBarIcon.image(percentage: 80).size
    for level in [0, 7, 10, 11, 80, 99, 100] {
        let icon = MenuBarIcon.image(percentage: level)
        #expect(icon.isTemplate)
        #expect(icon.size == MenuBarIcon.image(percentage: level, includeBolt: false).size)
        #expect(icon.size.height == mark.size.height)
        #expect(icon.size.width > mark.size.width)
        if (10...99).contains(level) { #expect(icon.size == regular) }

        let bitmap = try render(icon, scale: scale)
        let ink = (side..<bitmap.pixelsWide).filter { x in
            (0..<side).contains { y in (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 }
        }
        let first = try #require(ink.first)
        #expect((scale...(4 * scale)).contains(first - side))
        #expect(ink.count >= 12 * scale)
    }
}

@MainActor
func verifyMenuBarButton(
    _ button: NSStatusBarButton,
    startup: AppDelegate,
    preferences: PreferencesViewModel,
    hw: TestHardware
) throws {
    let combined = try #require(button.image)
    #expect(combined.isTemplate)
    #expect(button.title.isEmpty && button.imagePosition == .imageOnly)
    #expect(button.accessibilityLabel() == "Ampause")
    #expect(button.accessibilityValue() as? String == "80%")
    startup.powerChanged()
    #expect(button.image === combined)
    preferences.showPercentage = false
    let iconOnly = try #require(button.image)
    #expect(iconOnly.size.width < combined.size.width)
    #expect(iconOnly.isTemplate && iconOnly.size.width == iconOnly.size.height)
    #expect(button.toolTip == "Ampause — 80%")
    #expect(button.accessibilityValue() as? String == "80%")
    hw.level = 81
    startup.powerChanged()
    #expect(button.image === iconOnly)
    #expect(button.toolTip == "Ampause — 81%")
    #expect(button.accessibilityValue() as? String == "81%")
    hw.level = 80
    startup.powerChanged()
    preferences.showPercentage = true
    #expect(button.image?.size == combined.size)
    #expect(button.toolTip == "Ampause — 80%")
    hw.batteryError = .batteryMissing
    startup.powerChanged()
    #expect(button.image?.size == iconOnly.size)
    #expect(button.toolTip == "Ampause")
    #expect(button.accessibilityValue() as? String != "80%")
    #expect(button.imagePosition == .imageOnly)
    hw.batteryError = nil
    startup.powerChanged()
    #expect(button.image?.size == combined.size)
    #expect(button.toolTip == "Ampause — 80%")
    hw.controllerError = .unavailable
    startup.powerChanged()
    #expect(button.image?.size == iconOnly.size)
    #expect(button.toolTip == "Ampause")
    #expect(button.accessibilityValue() as? String != "80%")
    hw.controllerError = nil
    startup.powerChanged()
    #expect(button.image?.size == combined.size)
    #expect(button.toolTip == "Ampause — 80%")
}
