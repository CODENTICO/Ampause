import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model: ChargeViewModel
    private let family: MacFamily
    private let windows: WindowCoordinator
    private let menuBar: MenuBarController
    private let updates: UpdateCoordinator
    private var terminating = false

    var panel: PanelWindow { windows.panel }
    var settingsWindow: SettingsWindow? { windows.settingsWindow }
    var item: NSStatusItem { menuBar.item }
    var settingsMenu: NSMenu { menuBar.settingsMenu }

    init(model: ChargeViewModel = ChargeViewModel(statistics: .live()), family: MacFamily = .current) {
        self.model = model
        self.family = family
        windows = WindowCoordinator(model: model)
        menuBar = MenuBarController(model: model, windows: windows)
        updates = UpdateCoordinator(model: model.updates)
    }

    static func desktopAlert() -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = MacFamily.desktopMessage
        alert.informativeText = localized("Ampause needs a built-in battery to manage charging.")
        alert.addButton(withTitle: localized("Quit"))
        return alert
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        launch(event: NSAppleEventManager.shared().currentAppleEvent)
    }

    func launch(event: NSAppleEventDescriptor?) {
        let preferences = model.preferences
        NSApplication.shared.appearance = preferences.theme.appearance
        preferences.onThemeChange = { theme in
            NSApplication.shared.appearance = theme.appearance
        }
        let atLogin = LoginLaunch.isAutomatic(event)
        if family == .desktop {
            if !atLogin {
                NSApp.activate()
                Self.desktopAlert().runModal()
            }
            NSApp.terminate(nil)
            return
        }
        if LoginLaunch.canRegister(Bundle.main.bundleURL) {
            model.loginItem.configureAtLaunch(automatic: atLogin)
        }
        guard menuBar.attach() else { return }
        model.statistics.start(health: model.readings.health)
        model.beginLimitManagement()
        updates.start { [weak self] in self?.terminating ?? true }
        windows.start(atLogin: atLogin)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard family != .desktop else { return .terminateNow }
        guard !terminating else { return .terminateLater }
        guard updates.canQuit() else { return .terminateCancel }
        terminating = true
        Task {
            do {
                try await model.prepareToQuit()
                updates.installAfterRecovery()
                sender.reply(toApplicationShouldTerminate: true)
            } catch {
                if updates.cancelAfterRecoveryFailure(error) {
                    terminating = false
                    sender.reply(toApplicationShouldTerminate: false)
                    return
                }
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = localized("Couldn’t confirm the power settings before quitting.")
                alert.informativeText = localized(
                    "Check the power source and charge limit. You can refresh and try again.")
                alert.addButton(withTitle: localized("Stay in Ampause"))
                alert.addButton(withTitle: localized("Quit Anyway"))
                let quit = alert.runModal() == .alertSecondButtonReturn
                terminating = quit
                sender.reply(toApplicationShouldTerminate: quit)
                if !quit { windows.show() }
            }
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        updates.stop()
        windows.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard family != .desktop else { return false }
        if !windows.showingPanel, !LoginLaunch.isAutomatic(NSAppleEventManager.shared().currentAppleEvent) {
            windows.show()
        }
        return true
    }

    func powerChanged() { windows.powerChanged() }
}
