import SwiftUI

struct ChargeStatusLabel: View {
    let level: Int
    let title: String
    let pending: Bool
    let feedback: ReadingsViewModel.RefreshFeedback?
    @Environment(\.panelPalette) private var palette

    private var message: String {
        switch feedback {
        case .refreshing: localized("Refreshing…")
        case .updated: localized("Updated")
        case .capacityUnavailable: localized("Capacity unavailable")
        case nil: title
        }
    }

    private var help: String {
        if feedback == nil && pending { return localized("Waiting for macOS to report charging power.") }
        return message
    }

    var body: some View {
        HStack(spacing: 0) {
            Text("\(level)%")
                .font(.system(size: 21, weight: .semibold)).monospacedDigit()
                .fixedSize()
            Spacer(minLength: 8)
            HStack(spacing: 5) {
                if feedback == .updated { Image(systemName: "checkmark").accessibilityHidden(true) }
                Text(message)
                    .font(.system(size: 12.5, weight: .medium)).monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                if feedback == .refreshing {
                    ProgressView().controlSize(.mini).accessibilityLabel(message)
                }
            }
            .foregroundStyle(palette.secondaryText)
            .help(help)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(feedback == nil && pending ? localized("Waiting for charging power") : "")
    }
}
