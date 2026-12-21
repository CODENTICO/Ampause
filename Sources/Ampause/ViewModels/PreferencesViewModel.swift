import Foundation
import Observation
import PowerKit

struct SavedLimit: Equatable {
    let target: Thresholds
    // Older versions never captured the actual inactive bounds.
    let original: LimitRegisters?
    let applied: Thresholds

    init(target: Thresholds, original: LimitRegisters?, applied: Thresholds? = nil) {
        self.target = target
        self.original = original
        self.applied = applied ?? target
    }

    var holdAt: Int? { applied == target ? nil : applied.upper }
}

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

    var savedLimit: SavedLimit? {
        get {
            guard let data = defaults.dictionary(forKey: Self.limitKey) as? [String: Int],
                let percent = data["percent"], let target = try? Thresholds.limit(percent),
                let upper = data["upper"], let lower = data["lower"]
            else { return nil }
            // In 1.8.0 the pair 0/0 with no active field meant "unknown".
            if data["active"] == nil && upper == 0 && lower == 0 {
                return SavedLimit(target: target, original: nil)
            }
            guard let original = try? LimitRegisters(active: data["active"] ?? 2, upper: upper, lower: lower)
            else { return nil }
            guard let applied = try? target.holding(at: data["holdAt"]) else { return nil }
            return SavedLimit(target: target, original: original, applied: applied)
        }
        set {
            // An empty dictionary also records that migration is complete.
            var data: [String: Int] = [:]
            if let newValue {
                data = [
                    "percent": newValue.target.upper, "upper": newValue.original?.upper ?? 0,
                    "lower": newValue.original?.lower ?? 0,
                ]
                data["active"] = newValue.original?.active
                data["holdAt"] = newValue.holdAt
            }
            defaults.set(data, forKey: Self.limitKey)
        }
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
