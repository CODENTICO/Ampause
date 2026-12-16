import SwiftUI

struct EnergyModeMenu: View {
    let currentTitle: String
    let groups: [EnergyModeGroup]
    let isApplying: Bool
    let select: @MainActor (EnergyModeChoice) -> Void
    @Environment(\.panelPalette) private var palette

    var body: some View {
        HStack {
            Text(localized("Energy Mode"))
            Spacer()
            if isApplying {
                ProgressView().controlSize(.mini).accessibilityLabel(localized("Applying settings…"))
            }
            Menu {
                ForEach(groups) { group in
                    Section(group.title) {
                        Picker(group.title, selection: Binding(get: { group.selected }, set: { select($0) })) {
                            ForEach(group.choices, id: \.self) { choice in
                                Text(choice.title).tag(choice)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                }
            } label: {
                Text(currentTitle).foregroundStyle(palette.secondaryText)
            }
            .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
            .disabled(isApplying)
            .accessibilityLabel(localized("Energy Mode"))
            .accessibilityValue(Text(verbatim: currentTitle))
            .help(localized("Choose separate modes for battery and adapter power."))
        }
    }
}
