import SwiftUI

struct DetailRow: View {
    let name: String
    let value: String
    var isLoading = false
    @Environment(\.panelPalette) private var palette

    var body: some View {
        HStack {
            Text(name)
            Spacer()
            if isLoading {
                ProgressView().controlSize(.mini)
            } else {
                Text(value).monospacedDigit().foregroundStyle(palette.secondaryText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(isLoading ? localized("Calculating…") : value)
    }
}
