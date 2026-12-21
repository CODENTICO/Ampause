import AppKit

@MainActor
protocol PreparedUpdate {
    func discard()
    func install() throws
}

extension UpdateInstaller: PreparedUpdate {}

/// Stage the update before requesting termination. Installation is allowed
/// only after the power session has finished its recovery work.
@MainActor
final class UpdateCoordinator {
    private let model: UpdateViewModel
    private let prepare: (AppRelease) async throws -> any PreparedUpdate
    private let requestQuit: () -> Void
    private lazy var window = UpdateWindow(model: model)
    private var prepared: (any PreparedUpdate)?

    init(
        model: UpdateViewModel,
        prepare: @escaping (AppRelease) async throws -> any PreparedUpdate = { try await UpdateInstaller.prepare($0) },
        requestQuit: @escaping () -> Void = { NSApp.terminate(nil) }
    ) {
        self.model = model
        self.prepare = prepare
        self.requestQuit = requestQuit
    }

    func start(isTerminating: @escaping @MainActor () -> Bool) {
        model.present = { [weak self] interactive in self?.window.present(interactive: interactive) }
        model.install = { [weak self] release in
            self?.stage(release, isTerminating: isTerminating)
        }
        guard AppMetadata.current.isRunningBundle else { return }
        model.start()
        if CommandLine.arguments.dropFirst().first == "--update-failed" {
            model.installationFailed(UpdateError.installation)
        }
    }

    private func stage(_ release: AppRelease, isTerminating: @escaping @MainActor () -> Bool) {
        Task {
            do {
                let update = try await prepare(release)
                guard !isTerminating() else {
                    update.discard()
                    return
                }
                prepared = update
                model.preparingToRestart()
                // terminate() runs a nested AppKit loop until the delegate replies. Leave
                // the main queue free for the delegate's asynchronous power recovery.
                RunLoop.main.perform { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self, self.prepared != nil, !isTerminating() else { return }
                        self.requestQuit()
                    }
                }
            } catch {
                model.installationFailed(error)
            }
        }
    }

    func canQuit() -> Bool {
        guard model.isInstalling, prepared == nil else { return true }
        model.present?(true)
        return false
    }

    func installAfterRecovery() {
        guard let update = prepared else { return }
        prepared = nil
        do {
            try update.install()
        } catch {
            let alert = NSAlert()
            alert.messageText = localized("Couldn’t install the update. Reopen Ampause.")
            alert.runModal()
        }
    }

    func cancelAfterRecoveryFailure(_ error: Error) -> Bool {
        guard let update = prepared else { return false }
        update.discard()
        prepared = nil
        model.installationFailed(error)
        return true
    }

    func stop() {
        model.stop()
        prepared?.discard()
        prepared = nil
    }
}
