import SwiftUI

struct ChargeStatusLabel: View {
    let level: Int
    let title: String
    let pending: Bool
    @Environment(\.panelPalette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            Text("\(level)%")
                .font(.system(size: 21, weight: .semibold)).monospacedDigit()
                .fixedSize()
            Spacer(minLength: 8)
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium)).monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                if pending {
                    ProgressView().controlSize(.mini)
                        .accessibilityLabel(localized("Waiting for charging power"))
                }
            }
            .foregroundStyle(palette.secondaryText)
            .help(pending ? localized("Waiting for macOS to report charging power.") : title)
        }
        .accessibilityElement(children: .combine)
    }
}
