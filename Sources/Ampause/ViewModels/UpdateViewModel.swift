import Foundation
import Observation

@MainActor @Observable
final class UpdateViewModel {
    enum Status: Equatable {
        case idle, checking, current, checkFailed
        case available(AppRelease)
        case installing, restarting, installFailed, invalidUpdate, moveToApplications
    }

    private let defaults: UserDefaults
    private let fetch: () async throws -> AppRelease?
    private static let nextKey = "nextUpdateCheck"
    private static let lastKey = "lastUpdateCheck"
    private static let checkInterval: TimeInterval = 86_400
    private static let retryInterval: TimeInterval = 3_600
    private static let automaticKey = "automaticallyCheckUpdates"
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var request: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var interactive = false
    @ObservationIgnored var present: ((_ interactive: Bool) -> Void)?
    @ObservationIgnored var install: ((AppRelease) -> Void)?
    private(set) var lastChecked: Date?
    private(set) var status: Status = .idle

    var isInstalling: Bool { status == .installing || status == .restarting }

    var actionTitle: String {
        isInstalling ? localized("Show Update Progress…") : localized("Check for Updates…")
    }

    var automatic: Bool {
        didSet {
            defaults.set(automatic, forKey: Self.automaticKey)
            schedule()
        }
    }

    init(defaults: UserDefaults = .standard, fetch: @escaping () async throws -> AppRelease? = AppRelease.latest) {
        self.defaults = defaults
        lastChecked = defaults.object(forKey: Self.lastKey) as? Date
        self.fetch = fetch
        automatic = defaults.object(forKey: Self.automaticKey) as? Bool ?? true
    }

    func start() {
        started = true
        schedule()
    }

    func stop() {
        started = false
        timer?.cancel()
        timer = nil
        request?.cancel()
        request = nil
        interactive = false
        if status == .checking { status = .idle }
    }

    func delay(from now: Date) -> TimeInterval {
        guard let next = defaults.object(forKey: Self.nextKey) as? Date else { return 0 }
        return max(0, min(Self.checkInterval, next.timeIntervalSince(now)))
    }

    private func schedule() {
        timer?.cancel()
        guard started, automatic, request == nil, !isInstalling else { return }
        let seconds = max(15, delay(from: Date()))
        timer = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds), tolerance: .seconds(5)) } catch { return }
            self?.check(manual: false)
        }
    }

    func check(manual: Bool = true) {
        if isInstalling {
            if manual { present?(true) }
            return
        }
        guard manual || automatic else { return }
        if manual { interactive = true }
        if request != nil {
            if manual { present?(true) }
            return
        }
        timer?.cancel()
        status = .checking
        if manual { present?(true) }
        request = Task { [weak self, fetch] in
            guard !Task.isCancelled else { return }
            let result: Status
            do {
                result = try await fetch().map(Status.available) ?? .current
            } catch is UpdateError {
                result = .invalidUpdate
            } catch {
                result = .checkFailed
            }
            guard let self, !Task.isCancelled else { return }
            let manual = interactive
            request = nil
            interactive = false
            let retry = result == .checkFailed || result == .invalidUpdate
            let now = Date()
            if !retry {
                lastChecked = now
                defaults.set(now, forKey: Self.lastKey)
            }
            let interval = retry ? Self.retryInterval : Self.checkInterval
            defaults.set(now.addingTimeInterval(interval), forKey: Self.nextKey)
            status = result
            schedule()
            if !manual, automatic, case .available = result { present?(false) }
        }
    }

    func confirm() {
        guard case .available(let release) = status, let install else { return }
        timer?.cancel()
        status = .installing
        install(release)
    }

    func preparingToRestart() {
        status = .restarting
    }

    func installationFailed(_ error: Error) {
        switch error {
        case UpdateError.installLocation: status = .moveToApplications
        case UpdateError.invalidSignature, UpdateError.invalidUpdate: status = .invalidUpdate
        default: status = .installFailed
        }
        schedule()
        present?(true)
    }
}
