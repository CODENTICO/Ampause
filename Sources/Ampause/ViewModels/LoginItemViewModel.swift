import Foundation
import Observation
import ServiceManagement

@MainActor @Observable
final class LoginItemViewModel {
    private let service: any LoginItemService
    private let defaults: UserDefaults
    static let defaultHandledKey = "launchAtLoginDefaultHandled"
    private(set) var status: SMAppService.Status = .notRegistered
    private var failure: UserNotice?
    var errorMessage: String? { failure?.message }

    func dismissError() { failure = nil }

    init(service: any LoginItemService = SMAppService.mainApp, defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
    }

    // Remember only that the default was handled. macOS owns the actual setting.
    func configureAtLaunch(automatic: Bool) {
        refresh()
        guard !defaults.bool(forKey: Self.defaultHandledKey), status != .notFound else { return }
        if !automatic && status == .notRegistered {
            enabled = true
        } else {
            defaults.set(true, forKey: Self.defaultHandledKey)
        }
    }

    var requiresApproval: Bool { status == .requiresApproval }

    var enabled: Bool {
        get { status == .enabled }
        set {
            defaults.set(true, forKey: Self.defaultHandledKey)
            dismissError()
            refresh()
            guard enabled != newValue else { return }
            do {
                if newValue {
                    if status != .requiresApproval { try service.register() }
                } else {
                    try service.unregister()
                }
            } catch {
                status = service.status
                if status != .requiresApproval && enabled != newValue {
                    failure = .login
                }
                return
            }
            status = service.status
        }
    }

    func refresh() {
        let current = service.status
        if status != current { dismissError() }
        status = current
    }

    func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
