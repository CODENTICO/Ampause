import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model: ChargeViewModel
    private let family: MacFamily
    private(set) lazy var panel = PanelWindow(model: model)
    private(set) lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private(set) lazy var settingsMenu = SettingsMenu(model: model).makeMenu()
    private let events = PowerEvents()
    private var menuBarButton: MenuBarButton?
    private var terminating = false

    init(model: ChargeViewModel = ChargeViewModel(), family: MacFamily = .current) {
        self.model = model
        self.family = family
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
        guard let button = item.button else { return }
        menuBarButton = MenuBarButton(button)
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        panel.onDismiss = { [weak self] in
            self?.model.resetDraft()
        }
        let updateButton = { [weak self] in
            guard let self else { return }
            menuBarButton?.display(model.menuBarState)
        }
        model.onRefresh = updateButton
        model.modes.onSelectionChange = updateButton
        preferences.onMenuBarChange = updateButton
        model.beginLimitManagement()
        updateButton()
        if atLogin {
            powerChanged()
            startObserving()
        } else {
            show()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard family != .desktop else { return .terminateNow }
        guard !terminating else { return .terminateLater }
        terminating = true
        Task {
            do {
                try await model.prepareToQuit()
                sender.reply(toApplicationShouldTerminate: true)
            } catch {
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
                if !quit { show() }
            }
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        events.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard family != .desktop else { return false }
        if !panel.isVisible, !LoginLaunch.isAutomatic(NSAppleEventManager.shared().currentAppleEvent) {
            show()
        }
        return true
    }

    func powerChanged() {
        model.refresh()
        if panel.isVisible { model.readings.refreshHealth() }
    }

    @objc private func statusItemClicked() {
        if let event = NSApp.currentEvent,
            event.type == .rightMouseUp
                || (event.type == .leftMouseUp && event.modifierFlags.contains(.control))
        {
            panel.dismissPanel()
            model.loginItem.refresh()
            menuBarButton?.showSettings(settingsMenu)
        } else if panel.isVisible {
            panel.dismissPanel()
        } else {
            show()
        }
    }

    private func show() {
        guard let button = item.button else { return }
        model.loginItem.refresh()
        model.refresh()
        model.readings.refreshHealth()
        panel.present(under: button)
        startObserving()
    }

    private func startObserving() {
        events.start(
            isVisible: { [weak self] in self?.panel.isVisible == true },
            refresh: { [weak self] woke in
                if woke { self?.model.readings.resetRuntime() }
                self?.powerChanged()
            })
    }
}
