import AppKit
import Testing

@testable import Ampause
@testable import PowerKit

@Test func boltPriorityAndMonochromeOverride() {
    func indicator(_ level: Int?, _ status: ChargeStatus, lowPower: Bool = false, enabled: Bool = true)
        -> ChargeIndicator
    {
        ChargeIndicator(level: level, status: status, lowPower: lowPower, enabled: enabled)
    }
    #expect(indicator(80, .limitReached) == .neutral)
    #expect(indicator(100, .full) == .neutral)
    #expect(indicator(21, .discharging) == .neutral)
    #expect(indicator(21, .discharging, lowPower: true) == .lowPower)
    #expect(indicator(20, .discharging, lowPower: true) == .lowBattery)
    #expect(indicator(0, .idle) == .lowBattery)
    #expect(indicator(20, .starting, lowPower: true) == .charging)
    #expect(indicator(9, .charging(milliwatts: nil), lowPower: true) == .charging)
    #expect(indicator(nil, .starting, lowPower: true) == .neutral)
    #expect(indicator(9, .charging(milliwatts: 42_000), lowPower: true, enabled: false) == .neutral)
}

@MainActor
func verifyBoltColors(
    _ button: NSStatusBarButton, startup: AppDelegate, preferences: PreferencesViewModel, hw: TestHardware
) throws {
    let appearance = button.appearance
    let originalLevel = hw.level
    let originalSource = hw.online
    let originalCharging = hw.charging
    let originalPreference = preferences.colorIndicator
    defer {
        button.appearance = appearance
        hw.online = originalSource
        hw.level = originalLevel
        hw.charging = originalCharging
        hw.batteryError = nil
        preferences.colorIndicator = originalPreference
        startup.powerChanged()
    }
    let overlay = try #require(button.subviews.compactMap { $0 as? MenuBarBoltView }.first)
    let size = button.image?.size
    for dark in [false, true] {
        button.appearance = NSAppearance(named: dark ? .vibrantDark : .vibrantLight)
        func verify(_ indicator: ChargeIndicator) throws {
            startup.powerChanged()
            #expect(overlay.indicator == indicator)
            #expect(overlay.isHidden == (indicator == .neutral))
            #expect(button.image?.size == size)
            let snap = try #require(button.bitmapImageRepForCachingDisplay(in: button.bounds))
            button.cacheDisplay(in: button.bounds, to: snap)
            let frame = try #require(button.cell?.imageRect(forBounds: button.bounds))
            let scale = CGFloat(snap.pixelsWide) / button.bounds.width
            let x = Int((frame.minX + MenuBarIcon.diameter / 2) * scale)
            let y = snap.pixelsHigh / 2
            let color = try #require(snap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
            #expect(color.alphaComponent > 0.8)
            verifyColor(color, indicator: indicator)
            let ring = try #require(snap.colorAt(x: Int((frame.minX + 1) * scale), y: y)?.usingColorSpace(.sRGB))
            #expect(ring.saturationComponent < 0.1)
            #expect(dark ? ring.brightnessComponent > 0.8 : ring.brightnessComponent < 0.2)
            #expect(overlay.hitTest(CGPoint(x: frame.minX + MenuBarIcon.diameter / 2, y: frame.midY)) == nil)
        }
        hw.level = 68
        hw.online = true
        try verify(.neutral)
        hw.online = false
        try verify(.lowPower)
        #expect(button.toolTip?.contains(localized("Low Power")) == true)
        preferences.colorIndicator = false
        #expect(overlay.isHidden)
        #expect(button.toolTip == "Ampause — 68%")
        try verify(.neutral)
        preferences.colorIndicator = true
        #expect(!overlay.isHidden)
        hw.level = 17
        try verify(.lowBattery)
        hw.online = true
        hw.charging = true
        try verify(.charging)
        hw.batteryError = .batteryMissing
        startup.powerChanged()
        #expect(overlay.isHidden)
        #expect(button.toolTip == "Ampause")
        hw.batteryError = nil
        hw.charging = false
    }
}

@MainActor
func verifyGaugeColor(_ bitmap: NSBitmapImageRep, expected: ChargeIndicator) throws {
    // Inside the first 10% of the fill, clear of the border and the charging bolt.
    let scale = CGFloat(bitmap.pixelsWide) / PanelSurface.width
    let color = try #require(bitmap.colorAt(x: Int(21 * scale), y: Int(27 * scale))?.usingColorSpace(.sRGB))
    verifyColor(color, indicator: expected)
}

private func verifyColor(_ color: NSColor, indicator: ChargeIndicator) {
    switch indicator {
    case .neutral:
        #expect(color.saturationComponent < 0.1)
    case .adapterPower:
        #expect(color.greenComponent > max(color.redComponent, color.blueComponent) + 0.2)
    case .lowBattery:
        #expect(color.redComponent > max(color.greenComponent, color.blueComponent) + 0.2)
    case .drainingOnAC:
        #expect(color.redComponent > color.greenComponent && color.greenComponent > color.blueComponent)
    case .charging, .lowPower:
        #expect(min(color.redComponent, color.greenComponent) > color.blueComponent + 0.2)
    }
}
