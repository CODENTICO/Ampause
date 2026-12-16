struct MenuBarState: Equatable {
    let level: Int?
    let showPercentage: Bool
    let indicator: ChargeIndicator

    var visibleLevel: Int? { showPercentage ? level : nil }
    var usesTemplateBolt: Bool { indicator == .neutral }

    var accessibilityValue: String? {
        guard let level else { return nil }
        return ["\(level)%", indicator.title].compactMap { $0 }.joined(separator: ", ")
    }
}

extension ChargeViewModel {
    var menuBarState: MenuBarState {
        MenuBarState(
            level: readings.current?.source.percent, showPercentage: preferences.showPercentage,
            indicator: chargeIndicator)
    }
}
