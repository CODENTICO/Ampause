import SwiftUI

struct ChargePanel: View {
    let model: ChargeViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ChargeHeader(
                readings: model.readings, indicator: model.chargeIndicator, openSettings: { model.openSettings?() })
            Divider().padding(.bottom, 12)
            LoginNotices(loginItem: model.loginItem)
            if let error = model.readings.errorMessage {
                PanelNotice(text: error)
                ActionRow(title: localized("Try Again"), icon: "arrow.clockwise", perform: model.refresh)
            } else if model.readings.current != nil {
                ChargeDetails(readings: model.readings, showRuntime: model.preferences.showRuntime, modes: model.modes)
                    .disabled(model.busy)
                    .padding(.bottom, 14)
                if let error = model.modes.errorMessage {
                    PanelNotice(text: error, dismiss: model.modes.dismissError)
                }
                Divider()
                ChargeLimitEditor(
                    selection: Binding(get: { model.panel.selected }, set: { model.choose($0) }),
                    hint: model.panel.limitHint
                )
                .padding(.vertical, 13)
                .disabled(model.panel.limitLocked || model.modes.isApplying)
                if let error = model.actionError {
                    PanelNotice(text: error, dismiss: model.dismissError)
                    if model.launchFailed {
                        ActionRow(title: localized("Try Again"), icon: "arrow.clockwise", perform: model.refreshAll)
                    }
                }
                Divider().padding(.bottom, model.panel.controls == .unavailable ? 10 : 6)
                ChargeActions(model: model).disabled(model.modes.isApplying)
            }
        }
        .modifier(PanelSurface())
    }
}

private struct LoginNotices: View {
    let loginItem: LoginItemViewModel

    var body: some View {
        if let error = loginItem.errorMessage {
            PanelNotice(text: error, dismiss: loginItem.dismissError)
        }
        if loginItem.requiresApproval {
            ActionRow(
                title: localized("Allow Launch at Login in macOS…"), icon: "gearshape", perform: loginItem.openSettings
            )
            .padding(.bottom, 8)
        }
    }
}
