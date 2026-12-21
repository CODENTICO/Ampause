import Foundation
import PowerKit
import Testing

@testable import Ampause

@MainActor
private final class StagedUpdate: PreparedUpdate {
    var installs = 0
    var discards = 0
    func install() throws { installs += 1 }
    func discard() { discards += 1 }
}

@MainActor @Test(arguments: [true, false])
func updateWaitsForPowerRecovery(beforeInstalling success: Bool) async throws {
    let suite = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let release = AppRelease(version: try #require(AppVersion("2.0.0")), notes: "Notes", digest: Data())
    let model = UpdateViewModel(defaults: defaults, fetch: { release })
    let staged = StagedUpdate()
    var quitRequests = 0
    var quitInsideTask = false
    var presentations = 0
    let coordinator = UpdateCoordinator(
        model: model, prepare: { _ in staged },
        requestQuit: {
            quitInsideTask = withUnsafeCurrentTask { $0 != nil }
            quitRequests += 1
        })
    coordinator.start { false }
    defer { coordinator.stop() }
    model.present = { if $0 { presentations += 1 } }
    model.check(manual: false)
    let deadline = ContinuousClock.now.advanced(by: .seconds(2))
    while model.status == .checking && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(model.status == .available(release))
    model.confirm()
    #expect(!coordinator.canQuit() && presentations == 1)
    let quitDeadline = ContinuousClock.now.advanced(by: .seconds(2))
    while quitRequests == 0 && ContinuousClock.now < quitDeadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(quitRequests == 1 && coordinator.canQuit())
    #expect(!quitInsideTask)
    #expect(model.status == .restarting)
    #expect(staged.installs == 0 && staged.discards == 0)
    if success {
        coordinator.installAfterRecovery()
        #expect(staged.installs == 1 && staged.discards == 0)
    } else {
        #expect(coordinator.cancelAfterRecoveryFailure(ControlError.rollback))
        #expect(model.status == .installFailed && presentations == 2)
        #expect(staged.discards == 1 && staged.installs == 0)
    }
    coordinator.installAfterRecovery()
    #expect(!coordinator.cancelAfterRecoveryFailure(ControlError.rollback))
    #expect(staged.installs + staged.discards == 1)
}

@MainActor @Test func reopeningUpdateProgressDoesNotStartAnotherDownload() async throws {
    let suite = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let release = AppRelease(version: try #require(AppVersion("2.0.0")), notes: "Notes", digest: Data())
    var checks = 0
    var downloads = 0
    var presentations = 0
    let model = UpdateViewModel(defaults: defaults) {
        checks += 1
        return release
    }
    model.install = { _ in downloads += 1 }
    model.present = { if $0 { presentations += 1 } }
    model.check(manual: false)
    let deadline = ContinuousClock.now.advanced(by: .seconds(2))
    while model.status == .checking && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(model.status == .available(release))
    model.confirm()
    #expect(model.actionTitle == localized("Show Update Progress…"))
    model.check()
    model.check(manual: false)
    #expect(model.status == .installing && presentations == 1)
    model.preparingToRestart()
    model.check()
    model.confirm()
    #expect(model.status == .restarting && presentations == 2)
    #expect(checks == 1 && downloads == 1)
    model.installationFailed(UpdateError.installation)
    #expect(model.actionTitle == localized("Check for Updates…"))
}

@MainActor @Test func updateFinishingDuringQuitIsDiscarded() async throws {
    let suite = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let model = UpdateViewModel(defaults: defaults)
    let release = AppRelease(version: try #require(AppVersion("2.0.0")), notes: "Notes", digest: Data())
    let staged = StagedUpdate()
    var quitRequests = 0
    let coordinator = UpdateCoordinator(model: model, prepare: { _ in staged }, requestQuit: { quitRequests += 1 })
    coordinator.start { true }
    defer { coordinator.stop() }
    model.install?(release)
    let deadline = ContinuousClock.now.advanced(by: .seconds(2))
    while staged.discards == 0 && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(staged.discards == 1 && staged.installs == 0 && quitRequests == 0)
}
