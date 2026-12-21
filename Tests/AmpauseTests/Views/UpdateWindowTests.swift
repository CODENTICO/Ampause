import AppKit
import SwiftUI
import Testing

@testable import Ampause

@MainActor @Test func updateDialogFitsAvailableAndCurrentVersions() async throws {
    _ = NSApplication.shared
    let suite = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let version = try #require(AppVersion("2.0.0"))
    let notes =
        "### Русский\n\n- В меню видны версия Ampause и номер сборки.\n- Появилась проверка обновлений.\n\n### English\n\n- The menu shows the installed version and build.\n- Added update checks."
    var latest: AppRelease? = AppRelease(version: version, notes: notes, digest: Data())
    let model = UpdateViewModel(defaults: defaults) { latest }
    model.check()
    let deadline = ContinuousClock.now.advanced(by: .seconds(2))
    while model.status == .checking && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    let release = try #require(latest)
    try #require(model.status == .available(release))
    let panel = UpdateWindow(model: model)
    defer { panel.close() }
    let content = try #require(panel.contentView)
    if ProcessInfo.processInfo.environment["AMPAUSE_TEST_WINDOW"] == "1" {
        panel.present(interactive: false)
    }
    content.layoutSubtreeIfNeeded()
    let size = content.frame.size
    #expect(size.width == 440 && size.height >= 240 && size.height <= 500)
    for dark in [false, true] {
        panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let bitmap = try panelBitmap(content, dark: dark)
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: ".build/\(interfaceLanguage)-update\(dark ? "-dark" : "").png"))
    }
    latest = nil
    model.check()
    try await Task.sleep(for: .milliseconds(100))
    content.layoutSubtreeIfNeeded()
    #expect(model.status == .current)
    if panel.isVisible { #expect(content.frame.height < size.height) }
}
