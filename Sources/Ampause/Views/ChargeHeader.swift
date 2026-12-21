import SwiftUI

struct ChargeHeader: View {
    let readings: ReadingsViewModel
    let indicator: ChargeIndicator
    let openSettings: () -> Void
    @Environment(\.panelPalette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            if let level = readings.current?.source.percent {
                let status = readings.status
                BatteryGauge(level: level, charging: status.isCharging, indicator: indicator)
                ChargeStatusLabel(
                    level: level, title: status.headerTitle, statusDescription: status.title,
                    pending: status == .starting)
            } else {
                Label("Ampause", systemImage: "bolt.circle").font(.headline)
                Spacer()
            }
            Button(action: openSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 16)).frame(width: 24, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(palette.secondaryText)
            .padding(.trailing, -4)
            .help(localized("Settings…"))
            .accessibilityLabel(localized("Settings…"))
            .keyboardShortcut(",")
        }
        .frame(height: 54)
    }
}
