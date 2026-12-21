import SwiftUI

struct BatterySettings: View {
    let model: ChargeViewModel
    let navigation: SettingsNavigation
    // Keep an unconfirmed slider edit private to this window.
    @State private var draft: Int?

    private var locked: Bool { model.busy || model.modes.isApplying || model.readings.current == nil }
    private var edit: Int? { model.pendingLimit ?? draft }
    private var limit: Int { edit ?? model.panel.limit }

    var body: some View {
        if let message = model.readings.errorMessage {
            SettingsGroup {
                PanelNotice(text: message)
                Button(localized("Try Again"), action: model.refreshAll)
            }
        } else if let sample = model.readings.current {
            SettingsGroup {
                HStack(alignment: .top, spacing: 12) {
                    BatteryGauge(
                        level: sample.source.percent, charging: model.readings.status.isCharging,
                        indicator: model.chargeIndicator
                    )
                    .scaleEffect(1.48).frame(width: 58).padding(.top, 8)
                    metric("\(sample.source.percent)%", model.readings.status.title)
                    Divider()
                    metric(model.readings.capacityText, localized("Maximum Capacity"))
                    Divider()
                    metric(model.readings.health.cycleCount.map(String.init) ?? "—", localized("Cycle Count"))
                        .fixedSize(horizontal: true, vertical: false)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            SettingsGroup {
                limitEditor
                    .disabled(locked || model.paused != nil)
                if let message = model.actionError {
                    PanelNotice(text: message, dismiss: model.dismissError)
                    if model.launchFailed { Button(localized("Try Again"), action: model.refreshAll) }
                }
                Divider()
                SettingsSwitch(
                    icon: "battery.50percent", title: localized("Discharge to Charge Limit"),
                    explanation: dischargeDescription,
                    isOn: Binding(
                        get: { model.preferences.dischargeToLimit }, set: { model.setDischargeToLimit($0) })
                )
                .disabled(locked || model.paused != nil || draft != nil)
            }
            SettingsGroup {
                SettingsSwitch(
                    icon: "power", title: localized("Keep Limit After Quitting"), explanation: exitDescription,
                    isOn: Binding(
                        get: { model.preferences.keepLimitOnQuit }, set: { model.setKeepLimitOnQuit($0) })
                )
                .disabled(locked || draft != nil)
                Divider()
                SettingsLink(title: localized("How does the charge limit work?")) {
                    navigation.select(.help, topic: .limit)
                }
            }
            .onChange(of: model.panel.limit) { draft = nil }
            .onChange(of: model.paused) { draft = nil }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { event in
                if event.object is SettingsWindow { draft = nil }
            }
        }
    }

    private func metric(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: value).font(.system(size: 20, weight: .semibold)).monospacedDigit()
            SettingsCaption(label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var limitEditor: some View {
        let selection = Binding<Int>(
            get: { limit },
            set: { draft = $0 == model.panel.limit && !model.canForgetInactiveLimit ? nil : $0 })
        HStack {
            Text(localized("Charge Limit")).font(.system(size: 14, weight: .semibold))
            Spacer()
            Picker(localized("Charge Limit"), selection: selection) {
                ForEach(ChargePanelState.presets(including: limit), id: \.self) { value in
                    Text(verbatim: ChargePanelState.limitLabel(value)).tag(value)
                }
            }.labelsHidden().frame(width: limit == ChargePanelState.noLimit ? 135 : 86)
        }
        PercentageSlider(title: localized("Charge Limit"), value: selection, range: ChargePanelState.limitRange)
        if let hint = model.panel.restartHint(for: edit) { SettingsCaption(hint) }
        if let draft = edit {
            HStack {
                Spacer()
                Button(localized("Cancel")) { self.draft = nil }
                Button(ChargePanelState.confirmationLabel(draft)) {
                    model.choose(draft)
                    model.confirmLimit()
                    self.draft = nil
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var dischargeDescription: String {
        if model.preferences.dischargeToLimit {
            return localized("With the adapter connected, the battery may discharge to the selected limit.")
        }
        if model.panel.limit < ChargePanelState.noLimit, model.readings.status == .adapterPower,
            let level = model.readings.current?.source.percent, level > model.panel.limit
        {
            return localized(
                "Your Mac is on adapter power. Turn this on to discharge to \(model.panel.limit)% while plugged in.")
        }
        return localized("Above the limit, Ampause keeps the adapter connected without forcing a discharge.")
    }

    private var exitDescription: String {
        if model.preferences.keepLimitOnQuit {
            return localized("The charge limit stays active after Ampause quits. Choose No Limit to remove it.")
        }
        if model.panel.limit < ChargePanelState.noLimit {
            return localized(
                "Ampause restores the original settings on quit and reapplies the \(model.panel.limit)% limit on launch."
            )
        }
        return localized("Ampause restores the original settings on quit and reapplies your saved limit on launch.")
    }
}

struct EnergySettings: View {
    let model: ChargeViewModel
    let navigation: SettingsNavigation

    var body: some View {
        SettingsGroup {
            if let message = model.readings.errorMessage {
                PanelNotice(text: message)
                Button(localized("Try Again"), action: model.refreshAll)
            } else if model.modes.groups.isEmpty {
                SettingsCaption(localized("No energy modes are available on this Mac."))
            } else {
                ForEach(model.modes.groups) { group in
                    if group.id != model.modes.groups.first?.id { Divider() }
                    SettingsRow(group.symbol, group.title) {
                        Picker(
                            group.title, selection: Binding(get: { group.selected }, set: { model.modes.select($0) })
                        ) {
                            ForEach(group.choices, id: \.self) { choice in
                                Text(choice.title).tag(choice)
                            }
                        }
                        .frame(maxWidth: 222)
                        .disabled(model.busy || model.modes.isApplying)
                    }
                }
                if model.modes.isApplying { ProgressView().controlSize(.small) }
                if let message = model.modes.errorMessage {
                    PanelNotice(text: message, dismiss: model.modes.dismissError)
                }
            }
        }
        SettingsGroup(localized("How Energy Modes Work")) {
            SettingsCaption(
                localized(
                    "macOS remembers a separate energy mode for each power source. Only supported modes appear here."))
            SettingsLink(title: localized("Choosing an Energy Mode")) { navigation.select(.help, topic: .modes) }
        }
    }
}
