import SwiftUI

struct ChargeActions: View {
    let model: ChargeViewModel
    @Environment(\.panelPalette) private var palette

    var body: some View {
        let state = model.panel
        switch state.controls {
        case .applying:
            HStack(spacing: 9) {
                ProgressView().controlSize(.small)
                Text(localized("Applying settings…")).foregroundStyle(palette.secondaryText)
            }.frame(height: 32)
        case .confirm(let draft):
            ConfirmationRow(
                title: draft == 100 ? localized("Remove Limit") : localized("Set to \(draft)%"),
                cancel: model.resetDraft, confirm: model.confirmLimit
            )
        case .restoreLimit:
            ActionRow(title: localized("Restore \(state.limit)% Limit"), icon: "arrow.uturn.backward") {
                model.apply(.cancelFull)
            }
        case .restoreAdapter:
            ActionRow(title: localized("Switch to Power Adapter"), icon: "powerplug") { model.apply(.mains) }
            PanelNote(state.adapterHint).padding(.vertical, 4)
        case .unavailable:
            PanelNote(state.unavailableHint).padding(.bottom, 3)
        case .options:
            if state.canDischarge {
                ActionRow(
                    title: localized("Switch to Battery Power"), icon: "bolt.slash",
                    expanded: model.choosingTime, perform: model.toggleDischargeOptions
                )
                if model.choosingTime {
                    PanelNote(
                        localized(
                            "Your Mac may sleep with the lid closed. Adapter power resumes at 20% or when you quit Ampause."
                        )
                    )
                    .padding(.vertical, 6)
                    ActionRow(title: localized("For One Hour"), icon: "clock") { model.apply(.batteryHour) }
                    ActionRow(title: localized("Until I Switch Back"), icon: "hand.raised") { model.apply(.battery) }
                    ActionRow(title: localized("Cancel"), icon: "xmark", perform: model.resetDraft)
                }
            }
        }
        if state.showsTopUp && !model.choosingTime {
            ActionRow(title: localized("Charge to 100%"), icon: "bolt") { model.apply(.fullOnce) }
                .disabled(!state.canTopUp)
        }
    }
}
