package enum EnergySource: CaseIterable, Sendable {
    case battery, adapter
}

package enum EnergyMode: UInt8, CaseIterable, Sendable {
    case automatic = 0
    case low = 1
    case high = 2
}

package struct EnergyProfile: Equatable, Sendable {
    package let selected: EnergyMode
    package let choices: [EnergyMode]

    package init?(selected: EnergyMode, supportsLow: Bool, supportsHigh: Bool) {
        var modes: [EnergyMode] = [.automatic]
        if supportsLow { modes.append(.low) }
        if supportsHigh { modes.append(.high) }
        guard modes.count > 1, modes.contains(selected) else { return nil }
        self.selected = selected
        choices = modes
    }
}

package typealias EnergyProfiles = [EnergySource: EnergyProfile]

/// Six fixed requests, disjoint from charge limits and temporary power commands.
package struct EnergyModeChange: Equatable, Sendable {
    package let source: EnergySource
    package let mode: EnergyMode

    package init(source: EnergySource, mode: EnergyMode) {
        self.source = source
        self.mode = mode
    }

    package var byte: UInt8 { (source == .battery ? 110 : 113) + mode.rawValue }

    package init?(byte: UInt8) {
        switch byte {
        case 110...112: source = .battery
        case 113...115: source = .adapter
        default: return nil
        }
        guard let value = EnergyMode(rawValue: byte - (source == .battery ? 110 : 113)) else { return nil }
        mode = value
    }
}
