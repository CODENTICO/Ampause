import Foundation
import PowerKit

struct ChargePanelState {
    static let limitRange = PowerPolicy.limitRange
    let sample: PowerSample?
    let busy: Bool
    let paused: Thresholds?
    let resumeAt: Date?
    let draft: Int?
    let requestedLimit: Int?

    var limit: Int { requestedLimit ?? paused?.upper ?? sample?.settings.limit ?? 100 }
    var selected: Int { draft ?? limit }
    var limitLocked: Bool { busy || paused != nil }

    var canDischarge: Bool {
        guard let sample else { return false }
        return sample.onAdapter && sample.source.percent > PowerPolicy.adapterRecoveryLevel && paused == nil
    }

    var canTopUp: Bool {
        guard let sample else { return false }
        return sample.onAdapter && sample.source.percent < 100 && sample.settings.thresholds != nil && paused == nil
    }

    enum Controls: Equatable {
        case applying
        case confirm(Int)
        case restoreLimit, restoreAdapter, options, unavailable
    }

    var controls: Controls {
        guard let state = sample?.settings else { return .unavailable }
        if busy { return .applying }
        if let draft { return .confirm(draft) }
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
            return draft == 100 ? localized("Charge to 100% without a limit") : nil
        }
        return sample?.settings.thresholds == nil ? localized("Maximum charge is 100%") : nil
    }

    var unavailableHint: String {
        sample?.onAdapter == true
            ? localized("Switching to battery power requires more than 20% charge.")
            : localized("Connect the power adapter to use external power.")
    }

    var adapterHint: String {
        guard let resumeAt else {
            return localized("Switches back to the adapter at 20% charge.")
        }
        let time = resumeAt.formatted(date: .omitted, time: .shortened)
        return localized("Switches back at \(time) or at 20% charge.")
    }
}
