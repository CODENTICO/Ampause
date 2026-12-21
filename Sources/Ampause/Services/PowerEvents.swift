import AppKit
import IOKit.ps

/// Owns the system subscriptions and the single polling loop for one app instance.
@MainActor
final class PowerEvents: NSObject {
    private static let changed = Notification.Name("AmpausePowerSourceChanged")
    private var source: CFRunLoopSource?
    private var polling: Task<Void, Never>?
    private(set) var pollingInterval: Duration?
    private var refresh: ((Bool) -> Void)?

    func start(live: Bool, refresh: @escaping (_ woke: Bool) -> Void) {
        stop()
        self.refresh = refresh
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(powerSourceChanged), name: Self.changed, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(powerSourceChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
        source = IOPSNotificationCreateRunLoopSource(
            { _ in
                Task { @MainActor in
                    NotificationCenter.default.post(name: PowerEvents.changed, object: nil)
                }
            }, nil)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        schedule(live: live)
    }

    // Changing pages should neither replace the system subscriptions nor
    // wait for a background sleep to finish before starting live updates.
    func schedule(live: Bool) {
        let interval = Duration.seconds(live ? 4 : 60)
        guard let refresh, pollingInterval != interval else { return }
        polling?.cancel()
        pollingInterval = interval
        polling = Task {
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: interval, tolerance: .milliseconds(live ? 250 : 4000))
                } catch { break }
                guard !Task.isCancelled else { break }
                refresh(false)
            }
        }
    }

    @objc nonisolated private func powerSourceChanged(_ note: Notification) {
        Task { @MainActor [weak self] in self?.refresh?(false) }
    }
    @objc private func didWake(_ note: Notification) { refresh?(true) }

    func stop() {
        polling?.cancel()
        polling = nil
        pollingInterval = nil
        if let source { CFRunLoopSourceInvalidate(source) }
        source = nil
        refresh = nil
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
}
