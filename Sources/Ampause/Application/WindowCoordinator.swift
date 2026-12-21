import AppKit

/// The panel and the reusable settings window share one model and event stream.
@MainActor
final class WindowCoordinator {
    private let model: ChargeViewModel
    private let events: PowerEvents
    private var settingsPage: SettingsPage?
    private weak var button: NSStatusBarButton?
    private var awaitingPanel = false
    private(set) lazy var panel = PanelWindow(model: model)
    private(set) var settingsWindow: SettingsWindow?

    init(model: ChargeViewModel, events: PowerEvents = PowerEvents()) {
        self.model = model
        self.events = events
    }

    var showingPanel: Bool { awaitingPanel || panel.isVisible }

    func attach(to button: NSStatusBarButton) {
        self.button = button
        panel.onDismiss = { [weak self] in
            self?.model.panelDismissed()
            self?.updatePolling()
        }
        model.onInterruptedMode = { [weak self] in
            guard let self, !showingPanel else { return }
            presentPanel()
        }
        model.openSettings = { [weak self] in self?.showSettings() }
    }

    func start(atLogin: Bool) {
        events.start(live: !atLogin) { [weak self] woke in
            if woke {
                self?.model.readings.resetRuntime()
                self?.model.statistics.interrupt()
            }
            self?.powerChanged()
        }
        if atLogin { powerChanged() } else { show() }
    }

    func show() {
        model.loginItem.refresh()
        model.refresh(visible: true)
        presentPanel()
    }

    func presentPanel() {
        guard let button else { return }
        // A first asynchronous sample may still be in flight. Avoid showing
        // the missing-battery layout before the first result is known.
        awaitingPanel = model.readings.current == nil && model.readings.errorMessage == nil
        if !awaitingPanel { panel.present(under: button) }
        updatePolling()
    }

    func readingsChanged() {
        guard awaitingPanel, let button,
            model.readings.current != nil || model.readings.errorMessage != nil
        else { return }
        awaitingPanel = false
        panel.present(under: button)
    }

    func dismissPanel() {
        if awaitingPanel { model.panelDismissed() }
        awaitingPanel = false
        panel.dismissPanel()
        updatePolling()
    }

    private func showSettings() {
        dismissPanel()
        if settingsWindow == nil {
            let window = SettingsWindow(model: model)
            window.onVisiblePage = { [weak self] page in self?.settingsChanged(page) }
            settingsWindow = window
        }
        model.loginItem.refresh()
        settingsWindow?.present()
    }

    private func settingsChanged(_ page: SettingsPage?) {
        guard settingsPage != page else { return }
        let wasLive = settingsPage?.showsReadings == true
        settingsPage = page
        model.statistics.setVisible(page == .statistics)
        updatePolling()
        if !showingPanel, page?.showsReadings == true, !wasLive || page == .battery {
            powerChanged()
        }
    }

    private func updatePolling() {
        events.schedule(live: showingPanel || settingsPage?.showsReadings == true)
    }

    func powerChanged() {
        // Only these two surfaces need live capacity refreshes.
        model.refresh(visible: showingPanel || settingsPage == .battery)
    }

    func stop() {
        awaitingPanel = false
        events.stop()
    }
}
