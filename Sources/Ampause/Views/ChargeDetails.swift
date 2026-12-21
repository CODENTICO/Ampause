import SwiftUI

struct ChargeDetails: View {
    let readings: ReadingsViewModel
    let showRuntime: Bool
    let modes: EnergyModeViewModel

    var body: some View {
        VStack(spacing: 8) {
            DetailRow(name: localized("Power Source"), value: readings.powerSourceTitle)
            DetailRow(name: localized("Maximum Capacity"), value: readings.capacityRowValue)
                .help(localized("Battery capacity compared with when it was new, as reported by macOS."))
            if showRuntime {
                DetailRow(
                    name: readings.runtimeTitle, value: readings.runtimeText,
                    isLoading: readings.isCalculatingRuntime
                )
                .help(readings.runtimeHelp)
            }
            let groups = modes.groups
            if !groups.isEmpty {
                EnergyModeMenu(
                    currentTitle: modes.currentTitle, groups: groups, isApplying: modes.isApplying, select: modes.select
                )
            }
        }
    }
}
