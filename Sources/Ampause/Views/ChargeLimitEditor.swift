import SwiftUI

struct ChargeLimitEditor: View {
    @Binding var selection: Int
    let hint: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(localized("Charge Limit")).fontWeight(.medium)
                Spacer()
                LimitPresets(selection: $selection)
            }
            PercentageSlider(title: localized("Charge Limit"), value: $selection, range: ChargePanelState.limitRange)
            if let hint { PanelNote(hint) }
        }
    }
}

private struct LimitPresets: View {
    @Binding var selection: Int

    var body: some View {
        Menu {
            ForEach(ChargePanelState.presets, id: \.self) { value in
                Button {
                    selection = value
                } label: {
                    if selection == value {
                        Label(ChargePanelState.limitLabel(value), systemImage: "checkmark")
                    } else {
                        Text(ChargePanelState.limitLabel(value))
                    }
                }
            }
        } label: {
            Text(ChargePanelState.limitLabel(selection)).monospacedDigit().fontWeight(.medium)
        }
        .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
        .accessibilityLabel(localized("Charge limit presets"))
        .accessibilityValue(Text(verbatim: "\(selection)%"))
        .help(localized("Choose a charge limit"))
    }
}
