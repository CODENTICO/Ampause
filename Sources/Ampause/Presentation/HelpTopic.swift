import Foundation
import PowerKit

enum HelpTopic: String, CaseIterable, Identifiable {
    case limit, discharge, temporary, full, modes, colors, runtime, quit, updates

    var id: String { rawValue }

    static func matching(_ query: String) -> Self? {
        let terms = query.split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return nil }
        return allCases.first { topic in
            let text = topic.question + " " + topic.answer
            return terms.allSatisfy { text.localizedStandardContains(String($0)) }
        }
    }

    var question: String {
        switch self {
        case .limit: localized("How does the charge limit work?")
        case .discharge: localized("Why is the battery above the limit?")
        case .temporary: localized("How do I use battery power with the adapter attached?")
        case .full: localized("How do I charge to 100% just once?")
        case .modes: localized("Choosing an Energy Mode")
        case .colors: localized("Indicator Colors")
        case .runtime: localized("What does the runtime estimate mean?")
        case .quit: localized("What happens when I quit Ampause?")
        case .updates: localized("How are updates installed?")
        }
    }

    var answer: String {
        let range = PowerPolicy.limitRange
        let example = 80
        let recovery = PowerPolicy.adapterRecoveryLevel
        return switch self {
        case .limit:
            localized(
                "Choose a limit from \(range.lowerBound)% to \(PowerPolicy.noLimit - 1)% and confirm it. Charging can resume \(PowerPolicy.restartGap) percentage points below the limit. At \(example)%, that is \(example - PowerPolicy.restartGap)%. Choose No Limit to clear the saved value."
            )
        case .discharge:
            localized(
                "By default, Ampause keeps your Mac on adapter power when the battery is above the limit. Charge can fall naturally over time. Enable Discharge to Charge Limit to let the battery discharge while plugged in. The controller and macOS can report slightly different levels."
            )
        case .temporary:
            localized(
                "In the panel, choose Switch to Battery Power for one hour or until you switch back. This requires more than \(recovery)% charge. Ampause tries to reconnect the adapter at \(recovery)% or when you quit. Your Mac may sleep with the lid closed."
            )
        case .full:
            localized(
                "Connect the adapter, set a limit and choose Charge to 100% in the panel. Ampause restores your limit after a full charge. You can also restore it sooner from the panel."
            )
        case .modes:
            localized(
                "Automatic balances power and performance. Low Power reduces energy use. High Power is for sustained workloads on supported Macs. Choose a mode separately for battery and adapter power."
            )
        case .colors:
            localized(
                "Green means adapter power. Yellow with a bolt means charging, orange means battery drain while plugged in, and red warns of low charge. Yellow without the charging symbol indicates Low Power Mode."
            )
        case .runtime:
            localized(
                "Ampause estimates runtime at the current load. When connected to an adapter it estimates how long the battery would last unplugged. Allow about a minute for the first estimate."
            )
        case .quit:
            localized(
                "Closing the panel or settings leaves the limit active. On quit, Ampause normally restores the previous charging settings. It reapplies the saved limit on launch. Enable Keep Limit After Quitting to leave it active. macOS may ask for permission."
            )
        case .updates:
            localized(
                "Ampause can check GitHub daily. Open General to check manually. Review the release notes and confirm installation. Ampause verifies the signed update and restarts. macOS may ask for permission."
            )
        }
    }
}
