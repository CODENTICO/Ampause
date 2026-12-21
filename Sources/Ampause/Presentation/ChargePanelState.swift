import Foundation
import PowerKit

struct ChargePanelState {
    static let limitRange = PowerPolicy.limitRange
    static let noLimit = PowerPolicy.noLimit
    static let presets = [60, 70, 80, 90, noLimit]

    static func presets(including value: Int) -> [Int] {
        presets.contains(value) ? presets : (presets + [value]).sorted()
    }

    static func limitLabel(_ value: Int) -> String {
        value == noLimit ? localized("No Limit") : "\(value)%"
    }

    static func confirmationLabel(_ value: Int) -> String {
        value == noLimit ? localized("Remove Limit") : localized("Set to \(value)%")
    }

    let sample: PowerSample?
    let busy: Bool
    let paused: Thresholds?
    let resumeAt: Date?
    let draft: Int?
    let requestedLimit: Int?

    var limit: Int { requestedLimit ?? paused?.upper ?? sample?.settings.limit ?? Self.noLimit }
    var selected: Int { draft ?? limit }
    var limitLocked: Bool { busy || paused != nil }

    var canDischarge: Bool {
        guard let sample else { return false }
        return sample.onAdapter && sample.source.canSwitchToBattery && paused == nil
    }

    var canTopUp: Bool {
        guard let sample else { return false }
        return sample.source.canTopUp(with: sample.settings) && paused == nil
    }

    enum Controls: Equatable {
        case applying
        case confirm(Int)
        case restoreLimit, restoreAdapter, options, unavailable
    }

    var controls: Controls {
        guard let state = sample?.settings else { return .unavailable }
        if let draft { return .confirm(draft) }
        if busy { return .applying }
        if paused != nil { return .restoreLimit }
        if !state.adapterEnabled { return .restoreAdapter }
        return canDischarge || canTopUp ? .options : .unavailable
    }

    var showsTopUp: Bool {
        guard controls == .options || controls == .unavailable else { return false }
        return canTopUp || sample?.source.percent == 100
    }

    var limitHint: String? {
        if paused != nil {
            return localized("The \(limit)% limit returns after a full charge.")
        }
        if let draft {
            return draft == Self.noLimit ? localized("Charge to 100% without a limit") : nil
        }
        return sample?.settings.thresholds == nil ? localized("Maximum charge is 100%") : nil
    }

    func restartHint(for edit: Int?) -> String? {
        if paused != nil { return limitHint }
        if let edit {
            if let thresholds = try? Thresholds.limit(edit) {
                return localized("Charging can resume at \(thresholds.lower)% after confirmation.")
            }
            return localized("Charge to 100% without a limit")
        }
        guard let lower = sample?.settings.thresholds?.lower else { return localized("Maximum charge is 100%") }
        return localized("Charging can resume when the battery reaches \(lower)%.")
    }

    var unavailableHint: String {
        sample?.onAdapter == true
            ? localized("Switching to battery power requires more than \(PowerPolicy.adapterRecoveryLevel)% charge.")
            : localized("Connect the power adapter to use external power.")
    }

    var batteryModeHint: String {
        localized(
            "Your Mac may sleep with the lid closed. Adapter power resumes at \(PowerPolicy.adapterRecoveryLevel)% or when you quit Ampause."
        )
    }

    var adapterHint: String {
        guard let resumeAt else {
            return localized("Switches back to the adapter at \(PowerPolicy.adapterRecoveryLevel)% charge.")
        }
        let time = resumeAt.formatted(date: .omitted, time: .shortened)
        return localized("Switches back at \(time) or at \(PowerPolicy.adapterRecoveryLevel)% charge.")
    }
}
