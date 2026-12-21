import PowerKit

extension EnergyMode {
    var title: String {
        switch self {
        case .automatic: localized("Automatic")
        case .low: localized("Low Power")
        case .high: localized("High Power")
        }
    }
}

struct EnergyModeChoice: Hashable {
    let source: EnergySource
    let mode: EnergyMode
    var title: String { mode.title }
    var change: EnergyModeChange { EnergyModeChange(source: source, mode: mode) }
}

struct EnergyModeGroup: Identifiable {
    let id: EnergySource
    let profile: EnergyProfile
    var symbol: String { id == .adapter ? "powerplug" : "battery.75percent" }
    var title: String { id == .adapter ? localized("On Power Adapter") : localized("On Battery") }
    var selected: EnergyModeChoice { EnergyModeChoice(source: id, mode: profile.selected) }
    var choices: [EnergyModeChoice] {
        profile.choices.map { EnergyModeChoice(source: id, mode: $0) }
    }
}
