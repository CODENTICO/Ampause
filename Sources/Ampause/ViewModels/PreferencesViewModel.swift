import Foundation
import Observation

@MainActor @Observable
final class PreferencesViewModel {
    private let defaults: UserDefaults
    @ObservationIgnored var onThemeChange: ((DisplayTheme) -> Void)?
    @ObservationIgnored var onMenuBarChange: (() -> Void)?

    var theme: DisplayTheme {
        didSet {
            defaults.set(theme.rawValue, forKey: "displayTheme")
            onThemeChange?(theme)
        }
    }

    var showPercentage: Bool {
        didSet {
            defaults.set(showPercentage, forKey: "showPercentage")
            onMenuBarChange?()
        }
    }

    var colorIndicator: Bool {
        didSet {
            defaults.set(colorIndicator, forKey: "colorIndicator")
            onMenuBarChange?()
        }
    }

    var showRuntime: Bool {
        didSet { defaults.set(showRuntime, forKey: "showRuntime") }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.theme = defaults.string(forKey: "displayTheme").flatMap(DisplayTheme.init(rawValue:)) ?? .dark
        self.showPercentage = defaults.object(forKey: "showPercentage") as? Bool ?? true
        self.colorIndicator = defaults.object(forKey: "colorIndicator") as? Bool ?? true
        self.showRuntime = defaults.bool(forKey: "showRuntime")
    }
}
