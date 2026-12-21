import AppKit

@MainActor
final class MenuBarController: NSObject {
    private let model: ChargeViewModel
    private let windows: WindowCoordinator
    private var buttonView: MenuBarButton?
    private(set) lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private(set) lazy var settingsMenu = SettingsMenu(model: model) { [weak windows] in
        windows?.presentPanel()
    }.makeMenu()

    init(model: ChargeViewModel, windows: WindowCoordinator) {
        self.model = model
        self.windows = windows
    }

    func attach() -> Bool {
        guard let button = item.button else { return false }
        buttonView = MenuBarButton(button)
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        windows.attach(to: button)
        let display = { [weak self] in
            guard let self else { return }
            buttonView?.display(model.menuBarState)
        }
        model.onRefresh = { [weak windows] in
            display()
            windows?.readingsChanged()
        }
        model.modes.onSelectionChange = display
        model.preferences.onMenuBarChange = display
        display()
        return true
    }

    @objc private func clicked() {
        if let event = NSApp.currentEvent,
            event.type == .rightMouseUp || (event.type == .leftMouseUp && event.modifierFlags.contains(.control))
        {
            windows.dismissPanel()
            model.loginItem.refresh()
            buttonView?.showSettings(settingsMenu)
        } else if windows.showingPanel {
            windows.dismissPanel()
        } else {
            windows.show()
        }
    }
}
