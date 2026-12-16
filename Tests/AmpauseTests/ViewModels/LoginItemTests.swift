import AppKit
import ServiceManagement
import Testing

@testable import Ampause

@MainActor
private final class FakeLoginService: LoginItemService {
    var status: SMAppService.Status = .notRegistered
    var registrationStatus: SMAppService.Status = .enabled
    var fail = false
    var registrations = 0
    var removals = 0

    func register() throws {
        registrations += 1
        if fail { throw CocoaError(.fileWriteNoPermission) }
        status = registrationStatus
    }

    func unregister() throws {
        removals += 1
        if fail { throw CocoaError(.fileWriteNoPermission) }
        status = .notRegistered
    }
}

@MainActor @Test func loginPreferenceFollowsSystemSettings() throws {
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let service = FakeLoginService()
    let item = LoginItemViewModel(service: service, defaults: store)
    item.refresh()
    #expect(!item.enabled)
    #expect(service.registrations == 0)
    item.enabled = true
    item.enabled = true
    #expect(item.enabled)
    #expect(service.registrations == 1)
    let reopened = LoginItemViewModel(service: service, defaults: store)
    reopened.refresh()
    #expect(reopened.enabled)
    reopened.enabled = false
    #expect(service.removals == 1)
    item.refresh()
    #expect(!item.enabled)
    service.status = .enabled
    item.refresh()
    #expect(item.enabled)
    #expect(service.registrations == 1)
}

@MainActor @Test func loginApprovalAndFailures() throws {
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let service = FakeLoginService()
    let item = LoginItemViewModel(service: service, defaults: store)
    service.registrationStatus = .requiresApproval
    item.enabled = true
    #expect(!item.enabled)
    #expect(item.status == .requiresApproval)
    item.enabled = true
    #expect(service.registrations == 1)
    service.status = .enabled
    service.fail = true
    item.enabled = false
    #expect(item.enabled)
    #expect(item.errorMessage != nil)
    service.status = .notRegistered
    item.enabled = true
    #expect(!item.enabled)
    #expect(item.errorMessage != nil)
}

@MainActor @Test func detectLoginEventOnly() {
    func makeEvent(_ id: AEEventID) -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(
            eventClass: kCoreEventClass, eventID: id, targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    }
    let launch = makeEvent(kAEOpenApplication)
    #expect(!LoginLaunch.isAutomatic(nil))
    #expect(!LoginLaunch.isAutomatic(launch))
    #expect(!LoginLaunch.isAutomatic(makeEvent(kAEReopenApplication)))
    launch.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsServiceItem), forKeyword: keyAEPropData)
    #expect(!LoginLaunch.isAutomatic(launch))
    let login = NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem)
    launch.setParam(login, forKeyword: keyAEPropData)
    #expect(LoginLaunch.isAutomatic(launch))
    let unrelated = makeEvent(kAEOpenDocuments)
    unrelated.setParam(login, forKeyword: keyAEPropData)
    #expect(!LoginLaunch.isAutomatic(unrelated))
    let direct = makeEvent(kAEOpenApplication)
    direct.setParam(NSAppleEventDescriptor(boolean: true), forKeyword: keyAELaunchedAsLogInItem)
    #expect(LoginLaunch.isAutomatic(direct))
}

@MainActor @Test func loginDefaultsToOnOnlyOnce() throws {
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let service = FakeLoginService()
    let item = LoginItemViewModel(service: service, defaults: store)
    item.configureAtLaunch(automatic: false)
    #expect(item.enabled && service.registrations == 1)
    item.enabled = false
    let reopened = LoginItemViewModel(service: service, defaults: store)
    reopened.configureAtLaunch(automatic: false)
    #expect(!reopened.enabled && service.registrations == 1)
    reopened.enabled = true
    #expect(reopened.enabled && service.registrations == 2)
    service.status = .notRegistered
    reopened.configureAtLaunch(automatic: false)
    #expect(!reopened.enabled && service.registrations == 2)
}

@MainActor @Test func loginDefaultRespectsRegistrationAndApproval() throws {
    for existing in [SMAppService.Status.enabled, .requiresApproval, .notFound, .notRegistered] {
        let suite = "test." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let service = FakeLoginService()
        service.status = existing
        let item = LoginItemViewModel(service: service, defaults: store)
        item.configureAtLaunch(automatic: existing == .notRegistered)
        #expect(service.registrations == 0)
        #expect(item.enabled == (existing == .enabled))
        #expect(item.requiresApproval == (existing == .requiresApproval))
        service.status = .notRegistered
        item.configureAtLaunch(automatic: false)
        #expect(service.registrations == (existing == .notFound ? 1 : 0))
    }
}

@MainActor @Test func failedDefaultCanBeRetriedManually() throws {
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let service = FakeLoginService()
    service.fail = true
    let item = LoginItemViewModel(service: service, defaults: store)
    item.configureAtLaunch(automatic: false)
    item.refresh()
    #expect(!item.enabled && item.errorMessage != nil)
    service.fail = false
    item.configureAtLaunch(automatic: false)
    #expect(!item.enabled && service.registrations == 1)
    item.enabled = true
    #expect(item.enabled && item.errorMessage == nil)
}

@Test func onlyAppBundlesCanRegisterByDefault() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let app = directory.appendingPathComponent("Ampause.app")
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    #expect(LoginLaunch.canRegister(app))
    #expect(!LoginLaunch.canRegister(directory))
}

@MainActor @Test func loginDefaultWaitsForSystemApproval() throws {
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    let service = FakeLoginService()
    service.registrationStatus = .requiresApproval
    let item = LoginItemViewModel(service: service, defaults: store)
    item.configureAtLaunch(automatic: false)
    #expect(item.requiresApproval && !item.enabled)
    item.configureAtLaunch(automatic: false)
    #expect(service.registrations == 1)
    service.status = .enabled
    item.refresh()
    #expect(item.enabled && !item.requiresApproval)
}
