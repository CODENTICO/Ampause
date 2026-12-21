import SwiftUI

struct GeneralSettings: View {
    let model: ChargeViewModel

    var body: some View {
        @Bindable var login = model.loginItem
        @Bindable var preferences = model.preferences
        @Bindable var updates = model.updates
        @Bindable var language = LanguageSettings.shared
        SettingsGroup {
            SettingsSwitch(
                icon: "laptopcomputer", title: localized("Start at Login"),
                explanation: localized("Start Ampause in the menu bar when you log in."), isOn: $login.enabled)
            if let error = login.errorMessage {
                PanelNotice(text: error, dismiss: login.dismissError)
            }
            if login.requiresApproval {
                Button(localized("Allow Launch at Login in macOS…"), action: login.openSettings)
            }
            Divider()
            SettingsRow("globe", localized("Language")) {
                Picker(localized("Language"), selection: $language.selection) {
                    Text(localized("System")).tag(InterfaceLanguage.system)
                    Text(verbatim: "Русский").tag(InterfaceLanguage.russian)
                    Text(verbatim: "English").tag(InterfaceLanguage.english)
                }
                .frame(maxWidth: .infinity)
            }
        }
        SettingsGroup(localized("Appearance Options")) {
            AppearancePicker(theme: $preferences.theme)
            SettingsCaption(localized("The theme applies only to Ampause windows and the panel."))
        }
        SettingsGroup(localized("Updates")) {
            SettingsSwitch(
                icon: "arrow.triangle.2.circlepath", title: localized("Check Automatically"),
                explanation: localized("Check once a day"),
                isOn: $updates.automatic)
            Divider()
            SettingsRow(
                "square.and.arrow.down", AppMetadata.current.title,
                detail: updates.lastChecked.map {
                    let date = $0.formatted(
                        Date.FormatStyle(
                            date: .abbreviated, time: .shortened, locale: Locale(identifier: interfaceLanguage)))
                    return localized("Last checked \(date)")
                }
            ) {
                Button(localized("Check for Updates…")) { updates.check() }
                    .disabled(updates.status == .installing)
            }
        }
    }
}

struct MenuBarSettings: View {
    let model: ChargeViewModel
    let navigation: SettingsNavigation

    var body: some View {
        @Bindable var preferences = model.preferences
        SettingsGroup {
            SettingsRow("menubar.rectangle", localized("Menu Bar Preview")) {
                let state = model.menuBarState
                Image(nsImage: MenuBarIcon.image(percentage: state.visibleLevel, includeBolt: false))
                    .foregroundStyle(.white)
                    .overlay(alignment: .leading) {
                        let size = MenuBarIcon.diameter
                        Image(
                            nsImage: NSImage(size: CGSize(width: size, height: size), flipped: false) { rect in
                                AmpauseMark.draw(in: rect, ring: nil, bolt: state.indicator.color(dark: true) ?? .white)
                                return true
                            })
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color(white: 0.18), in: RoundedRectangle(cornerRadius: 7))
            }
            Divider()
            SettingsSwitch(
                icon: "percent", title: localized("Show Battery Percentage in Menu Bar"),
                explanation: localized("Show the current charge next to the power icon."),
                isOn: $preferences.showPercentage)
            Divider()
            SettingsSwitch(
                icon: "paintpalette", title: localized("Show Charge Indicator in Color"),
                explanation: localized("Use color to show charging, battery use and Low Power Mode."),
                isOn: $preferences.colorIndicator)
        }
        SettingsGroup(localized("Battery Panel")) {
            SettingsSwitch(
                icon: "clock", title: localized("Show Time Remaining"),
                explanation: localized("Estimate battery life at the current load, even while plugged in."),
                isOn: $preferences.showRuntime)
            Divider()
            SettingsLink(title: localized("Indicator Colors")) { navigation.select(.help, topic: .colors) }
        }
    }
}
