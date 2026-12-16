import SwiftUI

struct SettingsMenu: View {
    private let items: SettingsMenuItems
    @Environment(\.panelPalette) private var palette
    // The native borderless menu ignores SwiftUI's label font and image scale.
    private static let symbol =
        NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 15, weight: .regular))
        .map { Image(nsImage: $0) } ?? Image(systemName: "ellipsis.circle")

    init(model: ChargeViewModel) {
        items = SettingsMenuItems(
            preferences: model.preferences, loginItem: model.loginItem, refresh: model.refreshAll)
    }

    func makeMenu() -> NSMenu {
        NSHostingMenu(rootView: items)
    }

    var body: some View {
        Menu {
            items
        } label: {
            Self.symbol
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .tint(palette.secondaryText)
        .accessibilityLabel(localized("App Menu"))
    }
}

private struct SettingsMenuItems: View {
    @Bindable var preferences: PreferencesViewModel
    @Bindable var loginItem: LoginItemViewModel
    let refresh: () -> Void

    var body: some View {
        Toggle(localized("Show Battery Percentage in Menu Bar"), isOn: $preferences.showPercentage)
        Toggle(localized("Show Charge Indicator in Color"), isOn: $preferences.colorIndicator)
        Toggle(localized("Show Time Remaining"), isOn: $preferences.showRuntime)
        Menu(localized("Appearance"), systemImage: "circle.lefthalf.filled") {
            Picker(localized("Appearance"), selection: $preferences.theme) {
                ForEach(DisplayTheme.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }.pickerStyle(.inline).labelsHidden()
        }
        Divider()
        Button(localized("Refresh"), systemImage: "arrow.clockwise") {
            refresh()
        }.keyboardShortcut("r")
        Divider()
        Toggle(localized("Launch at Login"), isOn: $loginItem.enabled)
        Button(localized("Quit Ampause"), systemImage: "power") {
            NSApplication.shared.terminate(nil)
        }.keyboardShortcut("q")
    }
}
