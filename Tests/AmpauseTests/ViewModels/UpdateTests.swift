import CryptoKit
import Foundation
import Testing

@testable import Ampause

@Test func onlyNewerStableReleasesQualify() throws {
    let current = try #require(AppVersion("1.9.0"))
    func newer(_ tag: String, preview: Bool = false) throws -> String? {
        let data = Data(#"{"tag_name":"\#(tag)","draft":false,"prerelease":\#(preview)}"#.utf8)
        return try AppRelease.newerVersion(in: data, than: current)?.number
    }
    #expect(try newer("v1.11.0") == "1.11.0")
    #expect(try newer("v1.9.1") == "1.9.1")
    #expect(try newer("v1.9.0") == nil)
    #expect(try newer("v1.8.20") == nil)
    #expect(throws: UpdateError.self) { try newer("v2.0.0", preview: true) }
    for tag in ["v2.1", "v2.-9.1", "v2.0.1-beta", "2.0.1", "v1.02.3", "v1.2.3/../test"] {
        #expect(throws: UpdateError.self) { try newer(tag) }
    }
}

@Test func signedUpdateBindsImageVersionAndNotes() throws {
    let signer = Curve25519.Signing.PrivateKey()
    let publicKey = signer.publicKey.rawRepresentation
    let version = try #require(AppVersion("1.11.0"))
    let image = Data("release image".utf8)
    let digest = Data(SHA256.hash(data: image))
    let notes = "### Русский\n\n- **Пример**\n\n### English\n\n- **Example**\n"
    let payload = try JSONEncoder().encode([
        "version": version.number, "notes": notes, "digest": digest.base64EncodedString(),
    ])
    let signature = try signer.signature(for: payload)
    let data = try JSONEncoder().encode(["payload": payload, "signature": signature])
    let release = try AppRelease.verified(data, expected: version, publicKey: publicKey)
    #expect(release.changes(language: "ru") == "• Пример")
    #expect(release.changes(language: "en") == "• Example")
    #expect(release.changes(language: "es") == "• Example")
    try release.verifyImage(image)
    #expect(throws: UpdateError.self) { try release.verifyImage(image + Data([1])) }
    let different = try #require(AppVersion("1.11.1"))
    #expect(throws: UpdateError.self) { try AppRelease.verified(data, expected: different, publicKey: publicKey) }
    let other = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
    #expect(throws: UpdateError.self) { try AppRelease.verified(data, expected: version, publicKey: other) }
    let altered = try JSONEncoder().encode(["payload": payload + Data([32]), "signature": signature])
    #expect(throws: UpdateError.self) { try AppRelease.verified(altered, expected: version, publicKey: publicKey) }
    #expect(!UpdateInstaller.canReplace(URL(fileURLWithPath: "/Volumes/Ampause/Ampause.app")))
}

@MainActor @Test func dailyCheckIsSilentUntilNewReleaseAndWaitsForConsent() async throws {
    let suite = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let version = try #require(AppVersion("2.0.0"))
    let offered = AppRelease(version: version, notes: "Release notes", digest: Data())
    var latest: AppRelease?
    var requests = 0
    var offline = false
    let model = UpdateViewModel(defaults: defaults) {
        requests += 1
        if offline { throw URLError(.notConnectedToInternet) }
        return latest
    }
    var windows: [Bool] = []
    var installs: [AppRelease] = []
    model.present = { windows.append($0) }
    model.install = { installs.append($0) }
    func wait() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while model.status == .checking && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(model.status != .checking)
    }
    #expect(model.lastChecked == nil)
    #expect(model.automatic && model.delay(from: Date()) == 0)
    model.check(manual: false)
    try await wait()
    #expect(windows.isEmpty && requests == 1)
    let reopened = UpdateViewModel(defaults: defaults)
    #expect((86_390...86_400).contains(reopened.delay(from: Date())))
    #expect(model.lastChecked != nil && reopened.lastChecked == model.lastChecked)
    model.automatic = false
    #expect(!UpdateViewModel(defaults: defaults).automatic)
    model.check(manual: false)
    #expect(requests == 1 && model.status == .current)
    model.check()
    model.check()
    try await wait()
    #expect(requests == 2 && model.status == .current && windows.last == true)
    windows.removeAll()
    model.automatic = true
    let lastSuccess = model.lastChecked
    offline = true
    model.check(manual: false)
    try await wait()
    #expect(windows.isEmpty && model.status == .checkFailed)
    #expect(model.lastChecked == lastSuccess)
    #expect((3590...3600).contains(model.delay(from: Date())))
    offline = false
    latest = offered
    model.check(manual: false)
    try await wait()
    #expect(windows == [false] && model.status == .available(offered))
    #expect(installs.isEmpty)
    model.confirm()
    model.confirm()
    #expect(installs == [offered])
    model.installationFailed(UpdateError.invalidSignature)
    #expect(model.status == .invalidUpdate)
}

@MainActor @Test func manualReadingsRefreshReportsActualResult() async throws {
    let hw = TestHardware()
    var client = PowerClient.simulated(hw)
    client.health = { HealthReport(capacity: 91) }
    let model = ChargeViewModel(testing: client)
    func wait(_ readings: ReadingsViewModel) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while readings.refreshFeedback == .refreshing && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
    }
    model.refresh()
    #expect(model.readings.refreshFeedback == nil)
    hw.level = 92
    model.refreshFromMenu()
    #expect(model.readings.refreshFeedback == .refreshing)
    #expect(model.readings.capacityRowValue == localized("Refreshing…"))
    try await wait(model.readings)
    #expect(model.readings.refreshFeedback == .updated)
    #expect(model.readings.capacityRowValue == expectedText("Updated · 91%", "Обновлено · 91%"))
    #expect(model.readings.current?.source.percent == 92 && model.readings.health.maximumCapacity == 91)
    hw.batteryError = .batteryMissing
    model.refreshFromMenu()
    #expect(model.readings.errorMessage != nil && model.readings.refreshFeedback == nil)
    hw.batteryError = nil
    client.health = { nil }
    let missing = ChargeViewModel(testing: client)
    missing.refreshFromMenu()
    try await wait(missing.readings)
    #expect(missing.readings.refreshFeedback == .capacityUnavailable)
    #expect(missing.readings.capacityRowValue == expectedText("Unavailable", "Недоступна"))
    missing.readings.clearRefreshFeedback()
    #expect(missing.readings.refreshFeedback == nil)
    #expect(missing.readings.capacityRowValue == "—")
    #expect(hw.writes.isEmpty)
}

@MainActor @Test func stoppingAnUpdateCheckAllowsRestart() async throws {
    let name = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: name))
    defer { store.removePersistentDomain(forName: name) }
    var attempts = 0
    let updates = UpdateViewModel(defaults: store) {
        attempts += 1
        if attempts == 1 { try await Task.sleep(for: .seconds(10)) }
        return nil
    }
    updates.start()
    updates.check()
    let firstCheck = ContinuousClock.now.advanced(by: .seconds(2))
    while attempts == 0 && ContinuousClock.now < firstCheck { await Task.yield() }
    try #require(attempts == 1)
    updates.stop()
    #expect(updates.status == .idle && updates.lastChecked == nil)
    updates.start()
    defer { updates.stop() }
    updates.check()
    let deadline = ContinuousClock.now.advanced(by: .seconds(1))
    while updates.status == .checking && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(attempts == 2 && updates.status == .current)
    #expect(updates.lastChecked != nil)
}
