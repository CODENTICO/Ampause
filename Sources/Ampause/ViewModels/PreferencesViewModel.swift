import Foundation
import Observation
import PowerKit

@MainActor @Observable
final class PreferencesViewModel {
    private let defaults: UserDefaults
    private let legacyInstall: Bool
    private static let limitKey = "sessionChargeLimit"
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

    var keepLimitOnQuit: Bool {
        didSet { defaults.set(keepLimitOnQuit, forKey: "keepLimitOnQuit") }
    }

    var dischargeToLimit: Bool {
        didSet { defaults.set(dischargeToLimit, forKey: "dischargeToLimit") }
    }

    // An empty dictionary also records that migration is complete.
    var savedLimit: SavedLimit? {
        didSet { defaults.set(savedLimit?.record ?? [:], forKey: Self.limitKey) }
    }

    func prepareLimitMigration() {
        // A fresh install with a failed first reading must stay a fresh install
        // even after login registration has written its marker.
        if !legacyInstall && defaults.object(forKey: Self.limitKey) == nil { savedLimit = nil }
    }

    func migrateLegacyLimit(_ current: Thresholds?) {
        guard defaults.object(forKey: Self.limitKey) == nil else { return }
        if legacyInstall, let current, current.upper == 80, current.lower == 78 {
            savedLimit = SavedLimit(target: current, original: nil)
        } else {
            savedLimit = nil
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let record = defaults.dictionary(forKey: Self.limitKey) as? [String: Int]
        savedLimit = record.flatMap(SavedLimit.init(record:))
        // Snapshot the old launch marker before login registration can create it.
        legacyInstall = defaults.bool(forKey: LoginItemViewModel.defaultHandledKey)
        keepLimitOnQuit = defaults.bool(forKey: "keepLimitOnQuit")
        dischargeToLimit = defaults.bool(forKey: "dischargeToLimit")
        self.theme = defaults.string(forKey: "displayTheme").flatMap(DisplayTheme.init(rawValue:)) ?? .dark
        self.showPercentage = defaults.object(forKey: "showPercentage") as? Bool ?? true
        self.colorIndicator = defaults.object(forKey: "colorIndicator") as? Bool ?? true
        self.showRuntime = defaults.bool(forKey: "showRuntime")
    }
}
