import Foundation
import Observation

enum SettingsSection: CaseIterable {
    case settings, information

    var title: String {
        switch self {
        case .settings: localized("Settings")
        case .information: localized("Information")
        }
    }
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, menuBar, battery, statistics, energy, help, history, about

    var id: String { rawValue }

    var showsReadings: Bool {
        switch self {
        case .menuBar, .battery, .energy: true
        case .general, .statistics, .help, .history, .about: false
        }
    }

    var section: SettingsSection {
        switch self {
        case .general, .menuBar, .battery, .statistics, .energy: .settings
        case .help, .history, .about: .information
        }
    }

    var title: String {
        switch self {
        case .general: localized("General")
        case .menuBar: localized("Menu Bar")
        case .battery: localized("Battery Settings")
        case .statistics: localized("Statistics")
        case .energy: localized("Energy Mode")
        case .help: localized("Help")
        case .history: localized("Version History")
        case .about: localized("About")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .menuBar: "menubar.rectangle"
        case .battery: "battery.100percent"
        case .statistics: "chart.xyaxis.line"
        case .energy: "bolt"
        case .help: "questionmark.circle"
        case .history: "clock.arrow.circlepath"
        case .about: "info.circle"
        }
    }

    private var keywords: [String] {
        switch self {
        case .general:
            [
                localized("Start at Login"), localized("Launch at Login"), localized("Allow Launch at Login in macOS…"),
                localized("Language"), localized("Appearance"),
                localized("Appearance Options"), localized("Updates"), localized("Check for Updates Automatically"),
                localized("Light Appearance"), localized("Dark Appearance"), localized("Match System"),
                localized("System"), localized("Check for Updates"), "GitHub", "Русский", "English",
            ]
        case .menuBar:
            [
                localized("Show Battery Percentage in Menu Bar"), localized("Show Charge Indicator in Color"),
                localized("Show Time Remaining"), localized("Indicator Colors"),
            ]
        case .battery:
            [
                localized("Charge Limit"), localized("Discharge to Charge Limit"),
                localized("Keep Limit After Quitting"),
                localized("Maximum Capacity"), localized("Cycle Count"), localized("No Limit"), localized("Charging"),
            ]
        case .statistics:
            [
                localized("Charge Level"), localized("Maximum Capacity"), localized("Cycle Count"),
                localized("Mac Power Usage"), localized("Charging and Discharging"),
                localized("Charging Sessions"), localized("Record Battery History"),
            ]
        case .energy:
            [
                localized("Low Power"), localized("Automatic"), localized("High Power"), localized("On Battery"),
                localized("On Power Adapter"),
            ]
        case .help: []
        case .history: [localized("Updates")]
        case .about:
            [
                "Ampause", "GitHub", "codentico.tech", localized("Developer Website"), localized("Version"),
                localized("License"), localized("Warranty Disclaimer"),
            ]
        }
    }

    func matches(_ query: String) -> Bool {
        let terms = query.split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return true }
        if self == .help, HelpTopic.matching(query) != nil { return true }
        let text = ([title] + keywords).joined(separator: " ")
        return terms.allSatisfy { text.localizedStandardContains(String($0)) }
    }
}

@Observable @MainActor
final class SettingsNavigation {
    @ObservationIgnored var onPageChange: (() -> Void)?
    private(set) var page = SettingsPage.general {
        didSet {
            if page != oldValue { onPageChange?() }
        }
    }
    private struct Location {
        let page: SettingsPage
        let topic: HelpTopic?
    }
    private var location: Location { Location(page: page, topic: topic) }
    private var previous: [Location] = []
    private var next: [Location] = []
    private var collapsed: Set<SettingsSection> = []
    private var collapsedResults: Set<SettingsSection> = []
    var search = "" {
        didSet {
            if search != oldValue { collapsedResults.removeAll() }
        }
    }
    private(set) var searchRequest = 0
    var topic: HelpTopic?

    // A search reveals all matching sections without losing the normal sidebar layout.
    func isExpanded(_ section: SettingsSection) -> Bool {
        !(search.isEmpty ? collapsed : collapsedResults).contains(section)
    }

    func toggle(_ section: SettingsSection) {
        if search.isEmpty {
            collapsed.formSymmetricDifference([section])
        } else {
            collapsedResults.formSymmetricDifference([section])
        }
    }

    func select(_ destination: SettingsPage, topic: HelpTopic? = nil) {
        let target = destination == .help ? (topic ?? HelpTopic.matching(search)) : nil
        search = ""
        collapsed.remove(destination.section)
        if page != destination {
            previous.append(location)
            next.removeAll()
            page = destination
        }
        self.topic = target
    }

    func back() {
        guard let destination = previous.popLast() else { return }
        next.append(location)
        restore(destination)
    }

    func forward() {
        guard let destination = next.popLast() else { return }
        previous.append(location)
        restore(destination)
    }

    private func restore(_ destination: Location) {
        collapsed.remove(destination.page.section)
        page = destination.page
        topic = destination.topic
        search = ""
    }

    func focusSearch() {
        searchRequest += 1
    }
}
