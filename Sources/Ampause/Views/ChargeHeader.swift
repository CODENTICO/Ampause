import SwiftUI

struct ChargeHeader: View {
    let readings: ReadingsViewModel
    let indicator: ChargeIndicator
    let menu: SettingsMenu

    var body: some View {
        HStack(spacing: 8) {
            if let level = readings.current?.source.percent {
                let status = readings.status
                BatteryGauge(level: level, charging: status.isCharging, indicator: indicator)
                ChargeStatusLabel(level: level, title: status.title, pending: status == .starting)
            } else {
                Label("Ampause", systemImage: "bolt.circle").font(.headline)
                Spacer()
            }
            // Align the visible symbol with the values below, accounting for the menu's edge inset.
            menu.padding(.leading, 4).padding(.trailing, -4)
        }
        .frame(height: 54)
    }
}
