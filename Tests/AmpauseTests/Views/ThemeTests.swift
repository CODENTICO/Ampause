import AppKit
import SwiftUI
import Testing

@testable import Ampause

@MainActor
func panelBitmap(_ view: NSView, dark: Bool) throws -> NSBitmapImageRep {
    view.layoutSubtreeIfNeeded()
    let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    // The top margin is empty in every panel state, including the compact error view.
    let sample = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: 4)?.usingColorSpace(.sRGB))
    #expect(sample.alphaComponent > 0.95)
    #expect(dark ? sample.brightnessComponent < 0.3 : sample.brightnessComponent > 0.85)
    return bitmap
}

@MainActor @Test func themeChangesAreIndependentOfMenuBarPreferences() throws {
    let name = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: name))
    defer { store.removePersistentDomain(forName: name) }
    store.set("unknown", forKey: "displayTheme")
    let preferences = PreferencesViewModel(defaults: store)
    #expect(preferences.theme == .dark)
    #expect(preferences.theme.appearance?.name == .darkAqua)
    var changes: [DisplayTheme] = []
    preferences.onThemeChange = { changes.append($0) }
    preferences.theme = .light
    #expect(preferences.theme.appearance?.name == .aqua)
    preferences.showRuntime.toggle()
    preferences.showPercentage.toggle()
    preferences.colorIndicator.toggle()
    preferences.theme = .dark
    #expect(preferences.theme.appearance?.name == .darkAqua)
    preferences.theme = .system
    #expect(preferences.theme.appearance == nil)
    #expect(changes == [.light, .dark, .system])
    #expect(PreferencesViewModel(defaults: store).theme == .system)
}

@Test(arguments: [ColorScheme.light, .dark])
func secondaryTextContrast(scheme: ColorScheme) {
    var environment = EnvironmentValues()
    environment.colorScheme = scheme
    let normal = environment.panelPalette
    let increased = PanelPalette(scheme: scheme, contrast: .increased)

    func luminance(_ color: Color) -> Float {
        let c = color.resolve(in: environment)
        return 0.2126 * c.linearRed + 0.7152 * c.linearGreen + 0.0722 * c.linearBlue
    }

    let text = luminance(normal.secondaryText)
    let background = luminance(normal.surface)
    let ratio = (max(text, background) + 0.05) / (min(text, background) + 0.05)
    #expect(ratio >= 4.5)
    #expect(increased.secondaryText == .primary)
    #expect(increased.gaugeOutline != normal.gaugeOutline)
}
