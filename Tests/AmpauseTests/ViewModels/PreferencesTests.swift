import Foundation
import Testing

@testable import Ampause

@MainActor @Test func preferencesSurviveRelaunch() throws {
    let name = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: name))
    defer { store.removePersistentDomain(forName: name) }
    let initial = PreferencesViewModel(defaults: store)
    #expect(initial.theme == .dark)
    #expect(initial.showPercentage)
    #expect(initial.colorIndicator)
    #expect(!initial.showRuntime)
    initial.theme = .system
    initial.showPercentage = false
    initial.colorIndicator = false
    initial.showRuntime = true
    let restored = PreferencesViewModel(defaults: store)
    #expect(restored.theme == .system)
    #expect(!restored.showPercentage)
    #expect(!restored.colorIndicator)
    #expect(restored.showRuntime)
    restored.theme = .light
    restored.colorIndicator = true
    #expect(PreferencesViewModel(defaults: store).colorIndicator)
    restored.showRuntime = false
    #expect(PreferencesViewModel(defaults: store).theme == .light)
    #expect(!PreferencesViewModel(defaults: store).showRuntime)
}
