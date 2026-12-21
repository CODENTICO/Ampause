import SwiftUI

struct SettingsMenu: View {
    let model: ChargeViewModel
    let afterRefresh: () -> Void

    func makeMenu() -> NSMenu {
        NSHostingMenu(rootView: self)
    }

    var body: some View {
        Text(verbatim: AppMetadata.current.title)
        Divider()
        Button(localized("Settings…"), systemImage: "gearshape") { model.openSettings?() }
            .keyboardShortcut(",")
        Button(localized("Refresh Readings"), systemImage: "arrow.clockwise") {
            model.refreshFromMenu()
            afterRefresh()
        }
        .keyboardShortcut("r")
        .disabled(model.busy || model.modes.isApplying || model.readings.refreshFeedback == .refreshing)
        Divider()
        Button(localized("Check for Updates…"), systemImage: "arrow.down.circle") { model.updates.check() }
            .disabled(model.updates.status == .installing)
        Divider()
        Button(localized("Quit Ampause"), systemImage: "power") {
            NSApplication.shared.terminate(nil)
        }.keyboardShortcut("q")
    }
}
