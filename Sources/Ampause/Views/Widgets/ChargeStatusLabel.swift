import SwiftUI

struct ChargeStatusLabel: View {
    let level: Int
    let title: String?
    let statusDescription: String
    let pending: Bool
    @Environment(\.panelPalette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            Text("\(level)%")
                .font(.system(size: 21, weight: .semibold)).monospacedDigit()
                .fixedSize()
                .help(pending ? localized("Waiting for macOS to report charging power.") : statusDescription)
            Spacer(minLength: 8)
            if let title {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium)).monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                    .foregroundStyle(palette.secondaryText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(level)%"))
        .accessibilityValue(statusDescription)
        .accessibilityHint(pending ? localized("Waiting for charging power") : "")
    }
}
