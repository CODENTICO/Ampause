import AppKit
import Testing

@testable import Ampause
@testable import PowerKit

@MainActor @Test func settingsNavigationAndSearch() {
    let navigation = SettingsNavigation()
    navigation.back()
    navigation.forward()
    #expect(navigation.page == .general)
    let query = expectedText("  LIMIT charge ", " ЛИМИТ заряда  ")
    #expect(SettingsPage.battery.matches(query))
    #expect(!SettingsPage.energy.matches(query))
    #expect(SettingsPage.general.matches(expectedText("language", "язык")))
    #expect(SettingsPage.about.matches(expectedText("developer website", "сайт разработчика")))
    #expect(SettingsPage.about.matches(expectedText("warranty disclaimer", "отказ от гарантий")))
    #expect(SettingsPage.about.matches("codentico.tech"))
    #expect(SettingsPage.allCases.allSatisfy { $0.matches($0.title) })
    navigation.search = query
    navigation.select(.battery)
    #expect(navigation.search.isEmpty)
    navigation.select(.help, topic: .limit)
    #expect(navigation.topic == .limit)
    navigation.back()
    #expect(navigation.page == .battery && navigation.topic == nil)
    navigation.forward()
    #expect(navigation.page == .help && navigation.topic == .limit)
    navigation.back()
    navigation.select(.about)
    navigation.forward()
    #expect(navigation.page == .about)
    navigation.search = expectedText("lid closed", "закрытой крышке")
    #expect(SettingsPage.help.matches(navigation.search))
    navigation.select(.help)
    #expect(navigation.topic == .temporary)
    navigation.focusSearch()
    #expect(navigation.searchRequest == 1)
}

@MainActor @Test func settingsSectionsRespectSearchAndNavigation() {
    let navigation = SettingsNavigation()
    navigation.toggle(.information)
    #expect(!navigation.isExpanded(.information))
    #expect(navigation.isExpanded(.settings))
    navigation.search = SettingsPage.help.title
    #expect(navigation.isExpanded(.information))
    navigation.toggle(.information)
    #expect(!navigation.isExpanded(.information))
    navigation.search = SettingsPage.history.title
    #expect(navigation.isExpanded(.information))
    navigation.search = ""
    #expect(!navigation.isExpanded(.information))
    navigation.select(.help, topic: .limit)
    #expect(navigation.isExpanded(.information))
    navigation.toggle(.settings)
    navigation.back()
    #expect(navigation.isExpanded(.settings))
    navigation.toggle(.information)
    navigation.forward()
    #expect(navigation.isExpanded(.information))
    #expect(navigation.topic == .limit)
}

@Test func settingsVersionHistory() throws {
    let ru = VersionEntry.parse(AppResources.history, language: "ru")
    let en = VersionEntry.parse(AppResources.history, language: "en")
    #expect(ru.map(\.id) == en.map(\.id))
    let installed = try #require(AppMetadata.current.version)
    #expect(ru.first?.id == installed.number)
    #expect(ru.map(\.id).suffix(3) == ["1.11.0", "1.9.0", "1.7.7"])
    let update = try #require(ru.first { $0.id == "1.11.0" })
    let english = try #require(en.first { $0.id == "1.11.0" })
    #expect(update.notes.contains("Обновить показания"))
    #expect(update.notes.contains("раз в сутки"))
    #expect(!update.notes.contains("Refresh Readings"))
    #expect(english.notes.contains("Refresh Readings"))
    #expect(english.notes.contains("daily"))
    #expect(!english.notes.contains("Обновить показания"))
    #expect(ru.allSatisfy { !$0.notes.contains("###") && !$0.notes.contains("**") })
    #expect(VersionEntry.parse("## invalid", language: "en").isEmpty)
}

@MainActor @Test func settingsWindowLayout() async throws {
    _ = NSApplication.shared
    let suite = "test." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    // Pin the displayed clock for reproducible before/after captures.
    let timestamp = ProcessInfo.processInfo.environment["AMPAUSE_SNAPSHOT_TIME"].flatMap(TimeInterval.init)
    store.set(Date(timeIntervalSince1970: timestamp ?? 1_800_000_000), forKey: "lastUpdateCheck")
    let hw = TestHardware()
    hw.level = 91
    var power = PowerClient.simulated(hw)
    power.inputs.telemetry = { PowerReading(updated: Date(), load: nil, batteryMW: 0, adapterMW: 11_000) }
    let preferences = PreferencesViewModel(defaults: store)
    let model = ChargeViewModel(preferences: preferences, power: power, updates: UpdateViewModel(defaults: store))
    model.refreshAll()
    await model.readings.health.waitForRefresh()
    #expect(model.panel.restartHint(for: nil)?.contains("78%") == true)
    #expect(model.panel.restartHint(for: 74)?.contains("72%") == true)
    #expect(model.panel.restartHint(for: 100) == localized("Charge to 100% without a limit"))
    let window = SettingsWindow(model: model)
    defer { window.close() }
    let host = try #require(window.contentView)
    let frame = try #require(host.superview)
    #expect(window.toolbar == nil)
    #expect(window.titleVisibility == .visible)
    #expect(window.title == expectedText("Ampause Settings", "Настройки Ampause"))
    #expect(host.bounds.width >= window.contentMinSize.width)
    for dark in [false, true] {
        preferences.theme = dark ? .dark : .light
        window.appearance = preferences.theme.appearance
        var renders: Set<Data> = []
        for page in SettingsPage.allCases {
            window.navigation.select(page, topic: page == .help ? .full : nil)
            try await Task.sleep(for: .milliseconds(35))
            host.needsLayout = true
            host.layoutSubtreeIfNeeded()
            frame.layoutSubtreeIfNeeded()
            let bitmap = try #require(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
            frame.cacheDisplay(in: frame.bounds, to: bitmap)
            let standard = try #require(bitmap.converting(to: .sRGB, renderingIntent: .default))
            let data = try #require(standard.representation(using: .png, properties: [:]))
            #expect(data.count > 10_000)
            #expect(renders.insert(data).inserted)
            let name = "\(interfaceLanguage)-settings-\(page.rawValue)\(dark ? "-dark" : "").png"
            try data.write(to: URL(fileURLWithPath: ".build/\(name)"))
        }
    }
    #expect(hw.writes.isEmpty)
    #expect(hw.modeWrites.isEmpty)
    #expect(!model.busy && model.draft == nil)
}
